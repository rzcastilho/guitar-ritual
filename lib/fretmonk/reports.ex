defmodule Fretmonk.Reports do
  @moduledoc """
  Reporting a publication to the team (contracts/contexts.md § 1).

  Ids come from the scope or the route, never from form params. Every Repo call uses
  `log: false`: titles and comments are user text.
  """
  import Ecto.Query

  alias Fretmonk.Accounts
  alias Fretmonk.Accounts.{Scope, User}
  alias Fretmonk.Publications.Publication
  alias Fretmonk.{Clock, Repo}
  alias Fretmonk.Reports.{Report, ReportForm}
  alias Fretmonk.Reports.Workers.ForwardReport

  require Logger

  @repo_opts [log: false]

  @doc """
  A `ReportForm` changeset for `to_form/2`. Empty params give no reason and no comment;
  `action: :validate` is only set after the first submit by the caller.
  """
  @spec change_form(map()) :: Ecto.Changeset.t()
  def change_form(params \\ %{}), do: ReportForm.changeset(params)

  @doc "True iff the scope's user already reported the publication (any publication status)."
  @spec reported?(Scope.t(), term()) :: boolean()
  def reported?(%Scope{user: user}, publication_id) do
    case Ecto.UUID.cast(publication_id) do
      {:ok, id} ->
        Repo.exists?(
          from(r in Report, where: r.publication_id == ^id and r.reporter_id == ^user.id),
          @repo_opts
        )

      :error ->
        false
    end
  end

  @doc """
  Stores the scope user's report of a publication and enqueues its forwarding in the same
  transaction (data-model.md § 6). `url:` is the publication's gallery address, built by the
  caller on the server.

  A repeat report is `{:ok, :already_reported}` and writes nothing; more than `rate_max` reports
  in `rate_window_s` is `{:rate_limited, {:minutes | :hours, n}}`. Refusals are not counted.
  """
  @spec submit(Scope.t(), term(), map(), keyword()) ::
          {:ok, Report.t()}
          | {:ok, :already_reported}
          | {:rate_limited, {:minutes | :hours, pos_integer()}}
          | {:error, Ecto.Changeset.t()}
          | {:error, :not_found}
          | {:error, :unavailable}
          | {:error, :failed}
  def submit(%Scope{user: user}, publication_id, form_params, url: publication_url) do
    changeset = ReportForm.changeset(form_params)

    with {:ok, form} <- Ecto.Changeset.apply_action(changeset, :insert),
         {:ok, id} <- Ecto.UUID.cast(publication_id) do
      insert_report(user, id, form, publication_url)
    else
      {:error, %Ecto.Changeset{} = invalid} -> {:error, invalid}
      :error -> {:error, :not_found}
    end
  end

  defp insert_report(%User{} = user, publication_id, %ReportForm{} = form, publication_url) do
    Repo.transaction(
      fn ->
        lock_reporter(user.id)

        with {:ok, publication} <- fetch_publication(publication_id, user.id),
             :ok <- check_not_reported(publication.id, user.id),
             :ok <- check_rate(user.id),
             {:ok, report} <- insert(user, publication, form, publication_url) do
          report
        else
          {:error, reason} -> Repo.rollback(reason)
          {:done, result} -> result
        end
      end,
      @repo_opts
    )
    |> case do
      {:ok, %Report{} = report} -> {:ok, report}
      {:ok, :already_reported} -> {:ok, :already_reported}
      {:ok, {:rate_limited, _wait} = limited} -> limited
      {:error, :not_found} -> {:error, :not_found}
      {:error, :unavailable} -> {:error, :unavailable}
      {:error, _} -> {:error, :failed}
    end
  rescue
    _error -> {:error, :failed}
  end

  # Serialises one reporter's submissions so the duplicate and rate checks cannot race.
  defp lock_reporter(user_id) do
    Repo.one!(
      from(u in User, where: u.id == ^user_id, select: u.id, lock: "FOR UPDATE"),
      @repo_opts
    )
  end

  defp fetch_publication(id, reporter_id) do
    publication =
      Repo.one(
        from(p in Publication, where: p.id == ^id, lock: "FOR SHARE", preload: :user),
        @repo_opts
      )

    case publication do
      nil -> {:error, :unavailable}
      %Publication{status: status} when status != :published -> {:error, :unavailable}
      %Publication{user_id: ^reporter_id} -> {:error, :not_found}
      %Publication{} = publication -> {:ok, publication}
    end
  end

  defp check_not_reported(publication_id, reporter_id) do
    if Repo.exists?(
         from(r in Report,
           where: r.publication_id == ^publication_id and r.reporter_id == ^reporter_id
         ),
         @repo_opts
       ),
       do: {:done, :already_reported},
       else: :ok
  end

  # At most `rate_max` stored reports per `rate_window_s`; refusals write nothing, so only
  # accepted reports count.
  defp check_rate(user_id) do
    config = Application.get_env(:fretmonk, __MODULE__, [])
    max = Keyword.get(config, :rate_max, 10)
    window = Keyword.get(config, :rate_window_s, 86_400)
    now = Clock.utc_now()
    since = DateTime.add(now, -window, :second)

    {count, oldest} =
      Repo.one(
        from(r in Report,
          where: r.reporter_id == ^user_id and r.inserted_at > ^since,
          select: {count(r.id), min(r.inserted_at)}
        ),
        @repo_opts
      )

    if count >= max do
      free_at = oldest |> DateTime.truncate(:second) |> DateTime.add(window, :second)
      {:done, {:rate_limited, wait(DateTime.diff(free_at, now, :millisecond))}}
    else
      :ok
    end
  end

  defp wait(milliseconds) do
    minutes = max(1, ceil(milliseconds / 60_000))
    if minutes < 60, do: {:minutes, minutes}, else: {:hours, ceil(minutes / 60)}
  end

  defp insert(user, publication, form, publication_url) do
    report = %Report{
      id: Ecto.UUID.generate(),
      publication_id: publication.id,
      reporter_id: user.id,
      reporter_name: Accounts.display_name(user),
      publication_title: publication.title,
      publication_url: publication_url,
      author_name: Accounts.display_name(publication.user),
      inserted_at: %{Clock.utc_now() | microsecond: {0, 6}}
    }

    changeset = Report.create_changeset(report, form)

    {count, _} =
      Repo.insert_all(
        Report,
        [Map.take(Ecto.Changeset.apply_changes(changeset), Report.__schema__(:fields))],
        Keyword.merge(@repo_opts,
          on_conflict: :nothing,
          conflict_target: [:publication_id, :reporter_id]
        )
      )

    if count == 0 do
      {:done, :already_reported}
    else
      {:ok, _job} = Oban.insert(ForwardReport.new(%{report_id: report.id}))
      {:ok, Ecto.Changeset.apply_changes(changeset)}
    end
  end

  @doc """
  Removes the reporter's identity from every report they made, forwarded or not: `reporter_id`
  and `reporter_name` become `nil`, so a pending report is still forwarded as "deleted account".
  Called before the `users` delete in the account-deletion paths.
  """
  @spec detach_reporter!(Ecto.UUID.t()) :: non_neg_integer()
  def detach_reporter!(user_id) do
    {count, _} =
      Repo.update_all(
        from(r in Report, where: r.reporter_id == ^user_id),
        [set: [reporter_id: nil, reporter_name: nil]],
        @repo_opts
      )

    count
  end

  @doc "The report with its publication, for forwarding; `nil` when missing or malformed id."
  @spec get_for_forwarding(term()) :: Report.t() | nil
  def get_for_forwarding(id) do
    case Ecto.UUID.cast(id) do
      {:ok, id} ->
        Repo.one(from(r in Report, where: r.id == ^id, preload: :publication), @repo_opts)

      :error ->
        nil
    end
  end

  @doc "Marks a report forwarded, once."
  @spec mark_forwarded(Ecto.UUID.t()) :: non_neg_integer()
  def mark_forwarded(id) do
    {count, _} =
      Repo.update_all(
        from(r in Report, where: r.id == ^id and is_nil(r.forwarded_at)),
        [set: [forwarded_at: DateTime.utc_now()]],
        @repo_opts
      )

    count
  end

  @doc """
  The team-channel body for a report preloaded with its publication
  (contracts/team-channel.md). Never carries an email address.
  """
  @spec payload(Report.t()) :: map()
  def payload(%Report{} = report) do
    report = Repo.preload(report, :publication, @repo_opts)

    %{
      "type" => "publication_report",
      "version" => 1,
      "report_id" => report.id,
      "submitted_at" => report.inserted_at |> DateTime.truncate(:second) |> DateTime.to_iso8601(),
      "publication" => %{
        "id" => report.publication_id,
        "title" => report.publication_title,
        "url" => report.publication_url
      },
      "author" => %{"id" => report.publication.user_id, "name" => report.author_name},
      "reason" => %{
        "code" => Atom.to_string(report.reason),
        "label" => Report.reason_label_en(report.reason)
      },
      "comment" => %{"content_type" => "text/plain", "text" => report.comment || "none"},
      "reporter" => reporter(report)
    }
  end

  defp reporter(%Report{reporter_id: nil}), do: %{"id" => nil, "name" => "deleted account"}
  defp reporter(%Report{} = r), do: %{"id" => r.reporter_id, "name" => r.reporter_name}

  @doc """
  The reports of a publication for the team (contracts/contexts.md § 6): explicit columns only,
  never an email, oldest first. A reporter whose account is gone is "deleted account".
  """
  @spec for_team(term()) :: {:ok, %{publication: map(), reports: [map()]}} | :not_found
  def for_team(publication_id) do
    with {:ok, id} <- Ecto.UUID.cast(publication_id),
         %{} = publication <- team_publication(id) do
      {:ok, %{publication: publication, reports: team_reports(id)}}
    else
      _ -> :not_found
    end
  end

  defp team_publication(id) do
    row =
      Repo.one(
        from(p in Publication,
          join: u in User,
          on: u.id == p.user_id,
          where: p.id == ^id,
          select: %{
            id: p.id,
            state: p.status,
            title: p.title,
            account_id: u.id,
            name: u.name
          }
        ),
        @repo_opts
      )

    row &&
      %{
        id: row.id,
        state: row.state,
        title: row.title,
        author: %{
          account_id: row.account_id,
          display_name: Accounts.display_name(%User{name: row.name})
        }
      }
  end

  defp team_reports(publication_id) do
    from(r in Report,
      where: r.publication_id == ^publication_id,
      order_by: [asc: r.inserted_at, asc: r.id],
      select: %{
        id: r.id,
        reason: r.reason,
        comment: r.comment,
        reporter_id: r.reporter_id,
        reporter_name: r.reporter_name,
        inserted_at: r.inserted_at,
        forwarded_at: r.forwarded_at
      }
    )
    |> Repo.all(@repo_opts)
    |> Enum.map(fn row ->
      %{
        id: row.id,
        reason: row.reason,
        reason_label: Report.reason_label_en(row.reason),
        comment: row.comment,
        reporter: reporter_for_team(row),
        submitted_at: row.inserted_at,
        forwarded: row.forwarded_at != nil
      }
    end)
  end

  defp reporter_for_team(%{reporter_id: nil}),
    do: %{account_id: nil, display_name: "deleted account"}

  defp reporter_for_team(%{reporter_id: id, reporter_name: name}),
    do: %{account_id: id, display_name: name}

  @doc "Logs `report_channel_missing` when the HTTP channel has no URL (R-10)."
  @spec log_channel_config() :: :ok
  def log_channel_config do
    config = Application.get_env(:fretmonk, __MODULE__, [])

    if config[:channel] == Fretmonk.Reports.Channel.Http and
         config[:channel_url] in [nil, ""] do
      Logger.error("report_channel_missing", event: "report_channel_missing", alert: true)
    end

    :ok
  end
end
