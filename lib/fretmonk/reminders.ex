defmodule Fretmonk.Reminders do
  @moduledoc """
  Practice reminders (spec 063): one email a day, at a time the account chose, when the day's
  plan has blocks left. This module is the only door the web layer uses; the schedule math,
  eligibility, email and workers live under `Fretmonk.Reminders.*`.

  Practice code paths never call this module (Constitution I), and reminders read no tier.
  """
  import Ecto.Query

  alias Fretmonk.Accounts.Scope
  alias Fretmonk.Clock
  alias Fretmonk.Reminders.{Day, Settings}
  alias Fretmonk.Repo

  # Bound parameters hold the account's setting, so queries are never logged.
  @repo_opts [log: false]

  @fallback_zone "America/Sao_Paulo"

  # Consecutive permanent rejections that stop the reminders (FR-032).
  @stop_after 3

  # Postmark bounce types that count as a permanent rejection (research R-09).
  @permanent_bounces ~w(HardBounce BadEmailAddress ManuallyDeactivated SpamComplaint)

  @doc "The saved setting of the account, or `nil` when it never saved one (reminders off)."
  def get_settings(%Scope{user: user}) do
    Repo.one(from(s in Settings, where: s.user_id == ^user.id), @repo_opts)
  end

  @doc """
  The reminder setting of `user` as it appears in the account data export (data-model.md § 5), or
  `nil` when the account never saved one. The token, counters, `armed_at` and day rows stay out.
  """
  def export(%{id: user_id}) do
    case Repo.get_by(Settings, [user_id: user_id], @repo_opts) do
      nil ->
        nil

      %Settings{} = settings ->
        %{
          enabled: settings.enabled,
          time_of_day:
            settings.time_of_day |> Time.truncate(:second) |> Calendar.strftime("%H:%M"),
          time_zone: settings.time_zone,
          stopped_for_rejections: settings.stopped_reason == :rejected
        }
    end
  end

  @doc """
  The form changeset for a scope (its saved setting, or a new one with the default 19:00) or for
  an already loaded `Settings`. Never touches the database beyond the read.
  """
  def change_settings(scope_or_settings, attrs \\ %{})

  def change_settings(%Scope{user: user} = scope, attrs) do
    settings = get_settings(scope) || %Settings{user_id: user.id, time_zone: @fallback_zone}
    change_settings(settings, attrs)
  end

  def change_settings(%Settings{} = settings, attrs),
    do: Settings.save_changeset(settings, attrs, Clock.utc_now())

  @doc """
  A usable IANA zone for `zone`: itself when known, else `"America/Sao_Paulo"` for an unknown,
  empty or missing value (FR-009).
  """
  def valid_zone(zone) do
    if Settings.valid_time_zone?(zone), do: zone, else: @fallback_zone
  end

  @doc """
  Saves the form of the Reminders screen. The first save inserts the setting with the validated
  device zone (or `"America/Sao_Paulo"`); later saves never change the zone (FR-009, FR-010).
  Saving never sends anything: `armed_at` makes only a later due instant eligible (FR-005).
  """
  def save(%Scope{user: user} = scope, attrs, device_zone) do
    settings =
      get_settings(scope) || %Settings{user_id: user.id, time_zone: valid_zone(device_zone)}

    settings
    |> Settings.save_changeset(attrs, Clock.utc_now())
    |> Repo.insert_or_update(@repo_opts)
  end

  @doc """
  Replaces the saved zone with `zone` (the "use this device's zone" action, FR-011) and re-arms the
  setting, so a reminder still ahead today in the new zone is sent and none right after the change.
  Time, switch and the stopped state stay as they are.
  """
  def use_zone(%Scope{} = scope, zone) do
    cond do
      not Settings.valid_time_zone?(zone) ->
        {:error, :invalid_zone}

      settings = get_settings(scope) ->
        settings
        |> Settings.zone_changeset(zone, Clock.utc_now())
        |> Repo.update(@repo_opts)

      true ->
        {:error, :no_settings}
    end
  end

  @doc "The personal turn-off link of a setting (contracts/email.md § 1)."
  def unsubscribe_url(%Settings{unsubscribe_token: token}) do
    FretmonkWeb.Endpoint.url() <> "/reminders/off/" <> Base.url_encode64(token, padding: false)
  end

  @doc """
  Turns reminders off for the setting named by the personal link `token` (the URL-safe base64 of
  its 32-byte `unsubscribe_token`). Only `enabled` changes: time, zone and the stopped state stay,
  so a repeated or older link has the same effect (FR-027, FR-028).

  Returns `{:ok, locale}` with the account's language, or `:error` for a malformed token or one
  that matches no setting (a deleted account included), so the caller reveals nothing else.
  """
  def turn_off_by_token(token) when is_binary(token) do
    with {:ok, raw} when byte_size(raw) == 32 <- Base.url_decode64(token, padding: false),
         %{id: id, locale: locale} <- find_by_token(raw) do
      Repo.update_all(
        from(s in Settings, where: s.id == ^id),
        [set: [enabled: false]],
        @repo_opts
      )

      {:ok, locale}
    else
      _no_match -> :error
    end
  end

  def turn_off_by_token(_token), do: :error

  defp find_by_token(raw) do
    Repo.one(
      from(s in Settings,
        join: u in assoc(s, :user),
        where: s.unsubscribe_token == ^raw,
        select: %{id: s.id, locale: u.locale}
      ),
      @repo_opts
    )
  end

  @doc """
  Counts one permanent rejection of the message of `day` (research R-09): the day row gets
  `rejected_at` (plus `changes`, e.g. `status: :dropped` for a synchronous refusal), the account's
  `rejection_count` goes up by one and, at the third in a row, the setting is turned off with
  `stopped_reason: :rejected`. A message already counted is not counted again.
  """
  def record_rejection(%Day{id: id, user_id: user_id}, changes \\ []) do
    Repo.transaction(fn ->
      marked =
        Repo.update_all(
          from(d in Day, where: d.id == ^id and is_nil(d.rejected_at)),
          [set: [rejected_at: Clock.utc_now()] ++ changes],
          @repo_opts
        )

      case marked do
        {1, _} -> count_rejection(user_id)
        {0, _} -> :ok
      end
    end)

    :ok
  end

  defp count_rejection(user_id) do
    Repo.update_all(
      from(s in Settings, where: s.user_id == ^user_id, update: [inc: [rejection_count: 1]]),
      [],
      @repo_opts
    )

    Repo.update_all(
      from(s in Settings,
        where: s.user_id == ^user_id and s.enabled and s.rejection_count >= ^@stop_after
      ),
      [set: [enabled: false, stopped_reason: :rejected]],
      @repo_opts
    )
  end

  @doc """
  Applies one report of the sending service (contracts/http-routes.md § 4): a permanent bounce or
  a spam complaint on a reminder message counts a rejection; a delivery resets the account's
  count. Any other record, and a message that matches no reminder, is ignored. Always `:ok`.
  """
  def record_report(%{"RecordType" => type, "MessageID" => message_id} = report)
      when is_binary(message_id) do
    day =
      Repo.one(
        from(d in Day,
          where: d.provider_message_id == ^message_id,
          order_by: [desc: d.inserted_at, desc: d.id],
          limit: 1
        ),
        @repo_opts
      )

    case {report_kind(type, report["Type"]), day} do
      {:rejection, %Day{} = day} -> record_rejection(day)
      {:delivery, %Day{user_id: user_id}} -> reset_rejections(user_id)
      _ignored -> :ok
    end
  end

  def record_report(_report), do: :ok

  defp report_kind("Bounce", type) when type in @permanent_bounces, do: :rejection
  defp report_kind("SpamComplaint", _type), do: :rejection
  defp report_kind("Delivery", _type), do: :delivery
  defp report_kind(_record_type, _type), do: :ignored

  defp reset_rejections(user_id) do
    Repo.update_all(
      from(s in Settings, where: s.user_id == ^user_id),
      [set: [rejection_count: 0]],
      @repo_opts
    )

    :ok
  end
end
