defmodule Fretmonk.Templates do
  @moduledoc """
  Team-managed template exercises (data-model.md § 1–4, research R-01/R-02/R-06).

  A template is an `exercises` row with no owner and a `team_key`. Its per-language texts live
  in `exercise_template_texts`; the `name`/`name_key`/`instructions` columns hold the display
  copy (the Portuguese text), so the existing library queries and joins work unchanged.
  """
  import Ecto.Query

  alias Fretmonk.Exercises.{AudioItem, Exercise, NameKey, VideoClip}
  alias Fretmonk.{Languages, Repo}
  alias Fretmonk.Templates.{Input, Material, TeamIdentity, TemplateChange, TemplateText}

  @repo_opts [log: false]

  @token_prefix "grt_"
  @default_days 180
  @max_changes 500
  @key_format ~r/\A[a-z0-9][a-z0-9-]{0,63}\z/

  @type result :: %{key: String.t(), status: :loaded | :updated | :unchanged}

  # The main row of a template carries the source language's text (the first configured one).
  defp source_language, do: Languages.content(Languages.source().code)

  @doc """
  Shows team templates in the content language `language` (research R-09).

  `rows` is a map or a list of maps (exercise structs or read-model maps). A row is a template
  row when `:template?` says so (default: it has a `:team_key`); its text fields come all from
  the `language` text row when one exists, otherwise all stay as they are (the Portuguese main
  row), so fields are never mixed. One query loads every text row. Own exercises and every
  other row pass through untouched.

  Options: `:id` (the key holding the exercise id, default `:id`), `:name` (the name key,
  default `:name`) and `:template?` (a function of the row).
  """
  @spec localize(map() | [map()], String.t(), keyword()) :: map() | [map()]
  def localize(rows, language, opts \\ [])

  def localize(rows, language, opts) when is_list(rows) do
    id_key = Keyword.get(opts, :id, :id)
    name_key = Keyword.get(opts, :name, :name)
    template? = Keyword.get(opts, :template?, &(Map.get(&1, :team_key) != nil))

    ids = for row <- rows, template?.(row), do: Map.fetch!(row, id_key)

    if language == source_language() or ids == [] do
      rows
    else
      texts = texts_by_exercise(Enum.uniq(ids), language)

      Enum.map(rows, fn row ->
        with true <- template?.(row),
             %TemplateText{} = text <- Map.get(texts, Map.fetch!(row, id_key)) do
          row
          |> put_present(name_key, text.name)
          |> put_present(:name_key, text.name_key)
          |> put_present(:instructions, text.instructions)
        else
          _ -> row
        end
      end)
    end
  end

  def localize(row, language, opts) when is_map(row),
    do: [row] |> localize(language, opts) |> hd()

  defp put_present(row, key, value),
    do: if(Map.has_key?(row, key), do: Map.put(row, key, value), else: row)

  defp texts_by_exercise(ids, language) do
    from(t in TemplateText, where: t.exercise_id in ^ids and t.language == ^language)
    |> Repo.all(@repo_opts)
    |> Map.new(&{&1.exercise_id, &1})
  end

  @doc """
  Loads or updates a batch of templates, all or nothing.

  The whole request is validated first; nothing is written when any item is invalid. Writes
  and change records happen in one transaction with `FOR UPDATE` row locks, so concurrent
  pushes of the same key serialize. A record is written only for `:loaded` and `:updated`.
  """
  @spec apply_batch(TeamIdentity.t(), term()) :: {:ok, [result()]} | {:error, [Input.error()]}
  def apply_batch(%TeamIdentity{} = identity, params) do
    Fretmonk.TeamContent.apply_templates(identity, params)
  end

  @doc """
  Finds the identity a plaintext token belongs to. Valid only while not revoked and not
  expired; unknown, revoked, expired and malformed tokens are indistinguishable.
  """
  @spec authenticate(term()) :: {:ok, TeamIdentity.t()} | :error
  def authenticate(token) when is_binary(token) do
    case identify(["Bearer " <> token]) do
      {:ok, identity} -> {:ok, identity}
      {:error, _kind} -> :error
    end
  end

  def authenticate(_token), do: :error

  @doc """
  Classifies the raw `authorization` header values of a request (research R-03).

  A missing, repeated, non-Bearer, empty, non-`grt_` or oversized credential is
  `:missing_credential`; a well-formed token with an unknown hash, or expired and not revoked,
  is `:invalid_credential`; a token of a revoked identity is `:revoked_credential` (revocation
  wins over expiry).
  """
  @spec identify(term()) ::
          {:ok, TeamIdentity.t()}
          | {:error, :missing_credential | :invalid_credential | :revoked_credential}
  def identify(["Bearer " <> token]) when byte_size(token) <= 200 do
    if String.starts_with?(token, @token_prefix) do
      lookup(token)
    else
      {:error, :missing_credential}
    end
  end

  def identify(_headers), do: {:error, :missing_credential}

  defp lookup(token) do
    hash = :crypto.hash(:sha256, token)

    from(i in TeamIdentity, where: i.token_hash == ^hash)
    |> Repo.one(@repo_opts)
    |> case do
      nil ->
        {:error, :invalid_credential}

      %TeamIdentity{revoked_at: %DateTime{}} ->
        {:error, :revoked_credential}

      %TeamIdentity{expires_at: expires_at} = identity ->
        if DateTime.compare(expires_at, DateTime.utc_now()) == :gt,
          do: {:ok, identity},
          else: {:error, :invalid_credential}
    end
  end

  @doc """
  Grants an identity valid for `days` (1–365). The plaintext token is returned once; only its
  SHA-256 is stored.
  """
  @spec grant_identity(term(), term()) ::
          {:ok, TeamIdentity.t(), String.t()} | {:error, Ecto.Changeset.t()}
  def grant_identity(label, days \\ @default_days) do
    token = @token_prefix <> Base.url_encode64(:crypto.strong_rand_bytes(32), padding: false)

    expires_at =
      if is_integer(days) and days in 1..365,
        do: DateTime.add(DateTime.utc_now(), days, :day),
        else: nil

    changeset =
      TeamIdentity.changeset(%TeamIdentity{}, %{
        label: label,
        token_hash: :crypto.hash(:sha256, token),
        expires_at: expires_at
      })

    changeset =
      if expires_at,
        do: changeset,
        else: Ecto.Changeset.add_error(changeset, :expires_at, "days must be between 1 and 365")

    with {:ok, identity} <- Repo.insert(changeset, @repo_opts) do
      {:ok, identity, token}
    end
  end

  @doc "All identities, newest first, without the token hash."
  @spec list_identities() :: [TeamIdentity.t()]
  def list_identities do
    from(i in TeamIdentity, order_by: [desc: i.inserted_at, desc: i.id])
    |> Repo.all(@repo_opts)
    |> Enum.map(&%{&1 | token_hash: nil})
  end

  @doc "Revokes an identity immediately; revoking twice keeps the first time."
  @spec revoke_identity(term()) :: :ok | {:error, :not_found}
  def revoke_identity(id) do
    with {:ok, uuid} <- Ecto.UUID.cast(id),
         %TeamIdentity{} = identity <- Repo.get(TeamIdentity, uuid, @repo_opts) do
      from(i in TeamIdentity, where: i.id == ^identity.id and is_nil(i.revoked_at))
      |> Repo.update_all([set: [revoked_at: DateTime.utc_now(), updated_at: DateTime.utc_now()]],
        log: false
      )

      :ok
    else
      _ -> {:error, :not_found}
    end
  end

  @doc "The change records of one template key, newest first (at most #{@max_changes})."
  @spec list_changes(term()) :: {:ok, [TemplateChange.t()]} | {:error, :key_invalid}
  def list_changes(key) when is_binary(key) do
    if Regex.match?(@key_format, key) do
      {:ok,
       from(c in TemplateChange,
         where: c.template_key == ^key,
         order_by: [desc: c.inserted_at, desc: c.id],
         limit: @max_changes
       )
       |> Repo.all(@repo_opts)}
    else
      {:error, :key_invalid}
    end
  end

  def list_changes(_key), do: {:error, :key_invalid}

  @doc """
  Applies validated items inside the caller's transaction (`Repo.transaction/2`): row locks by
  key, then load/update/unchanged per item with its change record. A concurrent first load of
  the same key rolls back with `:conflict`, which the caller may retry.
  """
  @spec apply_items(TeamIdentity.t(), [Input.t()]) :: [result()]
  def apply_items(%TeamIdentity{} = identity, items) do
    existing = lock_existing(items)
    Enum.map(items, &apply_item(identity, &1, Map.get(existing, &1.key)))
  end

  @doc "The keys, among `keys`, of listed templates (those with a Portuguese name)."
  @spec visible_keys([String.t()]) :: MapSet.t(String.t())
  def visible_keys(keys) when is_list(keys) do
    from(e in Exercise,
      where: e.team_key in ^keys and e.listed and is_nil(e.user_id),
      select: e.team_key
    )
    |> Repo.all(@repo_opts)
    |> MapSet.new()
  end

  defp lock_existing(items) do
    keys = Enum.map(items, & &1.key)

    ids =
      from(e in Exercise,
        where: e.team_key in ^keys,
        order_by: e.team_key,
        select: e.id,
        lock: "FOR UPDATE"
      )
      |> Repo.all(@repo_opts)

    from(e in Exercise, where: e.id in ^ids, preload: [:texts, :clips, :audio_items])
    |> Repo.all(@repo_opts)
    |> Map.new(&{&1.team_key, &1})
  end

  defp apply_item(identity, item, nil) do
    exercise =
      %Exercise{}
      |> Exercise.template_changeset(display_attrs(item, nil))
      |> Repo.insert(@repo_opts)
      |> case do
        {:ok, exercise} -> exercise
        {:error, %{errors: [team_key: _]}} -> Repo.rollback(:conflict)
        {:error, changeset} -> Repo.rollback(changeset)
      end

    replace_texts(exercise, item)
    replace_material(exercise, item)
    record(identity, "load", item.key)
    %{key: item.key, status: :loaded}
  end

  # Team content only: `existing` is found by `team_key`, so it is a template row (`user_id` is
  # null) that no user owns, never read-only (068 R-07). A user's customized copy is a separate
  # row that changes only through `Exercises.update_exercise/4`, which does check read-only.
  defp apply_item(identity, item, %Exercise{} = existing) do
    if unchanged?(existing, item) do
      %{key: item.key, status: :unchanged}
    else
      existing
      |> Exercise.template_changeset(display_attrs(item, existing))
      |> Ecto.Changeset.put_change(:lock_version, existing.lock_version + 1)
      |> Repo.update(@repo_opts)
      |> case do
        {:ok, exercise} ->
          replace_texts(exercise, item)
          replace_material(exercise, item)

        {:error, changeset} ->
          Repo.rollback(changeset)
      end

      record(identity, "update", item.key)
      %{key: item.key, status: :updated}
    end
  end

  # The display copy is the Portuguese text. Without one the template is unlisted: it keeps
  # the last Portuguese copy when it had been listed, otherwise shows its English text (R-02).
  defp display_attrs(item, existing) do
    source = source_language()

    {name, instructions, listed} =
      case item.texts do
        %{^source => text} ->
          {text.name, text.instructions, true}

        texts ->
          case existing do
            %Exercise{listed: true} ->
              {existing.name, existing.instructions, false}

            _ ->
              {_lang, text} = texts |> Enum.sort_by(&elem(&1, 0)) |> List.first()
              {text.name, text.instructions, false}
          end
      end

    %{
      team_key: item.key,
      listed: listed,
      name: name,
      name_key: NameKey.normalize(name),
      instructions: instructions,
      category: item.category,
      default_duration_minutes: item.default_duration_minutes,
      default_start_bpm: item.default_start_bpm,
      default_target_bpm: item.default_target_bpm,
      tuning: item.tuning,
      tablatures: item.tablatures,
      fretboard: item.fretboard,
      chords: item.chords,
      chord_label_mode: item.chord_label_mode
    }
  end

  defp unchanged?(%Exercise{} = existing, item) do
    stored =
      Map.new(existing.texts, &{&1.language, %{name: &1.name, instructions: &1.instructions}})

    existing.category == item.category and
      existing.default_duration_minutes == item.default_duration_minutes and
      existing.default_start_bpm == item.default_start_bpm and
      existing.default_target_bpm == item.default_target_bpm and
      stored == item.texts and
      Material.from_exercise(existing) == Material.from_input(item)
  end

  # Full replacement: clips and audio items not sent are removed; `position` is the list index.
  defp replace_material(%Exercise{id: id}, item) do
    from(c in VideoClip, where: c.exercise_id == ^id) |> Repo.delete_all(@repo_opts)
    from(a in AudioItem, where: a.exercise_id == ^id) |> Repo.delete_all(@repo_opts)
    now = DateTime.utc_now()

    clips =
      item.clips
      |> Enum.with_index()
      |> Enum.map(fn {clip, position} ->
        clip
        |> Map.merge(%{id: Ecto.UUID.generate(), exercise_id: id, position: position})
        |> Map.merge(%{inserted_at: now, updated_at: now})
      end)

    audio =
      item.audio_items
      |> Enum.with_index()
      |> Enum.map(fn {audio, position} ->
        audio
        |> Map.merge(%{id: Ecto.UUID.generate(), exercise_id: id, position: position})
        |> Map.merge(%{inserted_at: now, updated_at: now})
      end)

    if clips != [], do: Repo.insert_all(VideoClip, clips, @repo_opts)
    if audio != [], do: Repo.insert_all(AudioItem, audio, @repo_opts)
  end

  # Full replacement: languages not sent are removed (FR-016).
  defp replace_texts(%Exercise{id: id}, item) do
    from(t in TemplateText, where: t.exercise_id == ^id) |> Repo.delete_all(@repo_opts)
    now = DateTime.utc_now()

    rows =
      for {language, text} <- item.texts do
        %{
          id: Ecto.UUID.generate(),
          exercise_id: id,
          language: language,
          name: text.name,
          instructions: text.instructions,
          name_key: NameKey.normalize(text.name),
          inserted_at: now,
          updated_at: now
        }
      end

    Repo.insert_all(TemplateText, rows, @repo_opts)
  end

  defp record(%TeamIdentity{} = identity, action, key) do
    Repo.insert!(
      %TemplateChange{
        team_identity_id: identity.id,
        identity_label: identity.label,
        action: action,
        template_key: key
      },
      @repo_opts
    )
  end
end
