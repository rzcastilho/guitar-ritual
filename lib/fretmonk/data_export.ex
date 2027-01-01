defmodule Fretmonk.DataExport do
  @moduledoc """
  The account data export (data-model.md, contracts/export-file.md).

  `build/2` reads everything the signed-in user owns in one read-only, repeatable-read
  transaction and returns an ordered document. Nothing is written or stored. `encode/1`
  turns the document into indented JSON and `filename/1` names the download.

  Every query is scoped by the scope's user id; no other identifier is accepted.
  """
  use Gettext, backend: FretmonkWeb.Gettext

  import Ecto.Query

  alias Fretmonk.Accounts.Scope
  alias Fretmonk.Accounts.SignInMethods
  alias Fretmonk.Accounts.User
  alias Fretmonk.Billing
  alias Fretmonk.Billing.Trials
  alias Fretmonk.Exercises.Exercise
  alias Fretmonk.Exercises.FaultInjection
  alias Fretmonk.Exercises.YouTubeLink
  alias Fretmonk.Languages
  alias Fretmonk.Plans.{Block, Plan, Tool}
  alias Fretmonk.Practice.{CompletedSession, TempoEntry}
  alias Fretmonk.Publications.Publication
  alias Fretmonk.Reminders
  alias Fretmonk.Repo
  alias Fretmonk.Templates

  @format_version 3
  @weekdays ~w(monday tuesday wednesday thursday friday saturday sunday)

  @type document :: Jason.OrderedObject.t()

  @doc """
  Builds the export document of `scope`'s user, generated at `now`.

  Runs inside a read-only, repeatable-read transaction, so the sections agree with each other
  and nothing can be written (FR-017).
  """
  @spec build(Scope.t(), DateTime.t()) :: document()
  def build(%Scope{user: %User{} = user} = scope, %DateTime{} = now) do
    FaultInjection.maybe_delay!(:data_export, user.id)
    FaultInjection.maybe_fail!(:data_export, user.id)

    # Inside an enclosing transaction (the test sandbox) the mode cannot be chosen any more.
    nested? = Repo.in_transaction?() or Repo.config()[:pool] == Ecto.Adapters.SQL.Sandbox

    {:ok, document} =
      Repo.transaction(
        fn ->
          unless nested?,
            do: Repo.query!("SET TRANSACTION ISOLATION LEVEL REPEATABLE READ, READ ONLY")

          assemble(scope, user, now)
        end,
        timeout: :timer.seconds(60)
      )

    document
  end

  @doc "The document as indented UTF-8 JSON (iodata)."
  @spec encode(document()) :: iodata()
  def encode(document), do: Jason.encode_to_iodata!(document, pretty: true)

  @doc "`fretmonk-data-YYYY-MM-DD.json`, with the UTC date of `now` (FR-018)."
  @spec filename(DateTime.t()) :: String.t()
  def filename(%DateTime{} = now) do
    date = now |> DateTime.shift_zone!("Etc/UTC") |> DateTime.to_date()
    "fretmonk-data-#{Date.to_iso8601(date)}.json"
  end

  defp assemble(scope, user, now) do
    exercises = load_exercises(user)
    own_ids = MapSet.new(exercises, & &1.id)

    object(
      [
        {"format_version", @format_version},
        {"generated_at", timestamp(now)},
        {"account", account(scope, user)}
      ] ++
        trial_section(user) ++
        [
          {"exercises", Enum.map(exercises, &exercise(&1, user))},
          {"plans", plans(scope, user)},
          {"publications", publications(user)},
          {"tempo_log", tempo_log(user, own_ids)},
          {"sessions", sessions(user)},
          {"billing", billing(user)}
        ]
    )
  end

  # --- trial -------------------------------------------------------------------------------

  # Spec 072, FR-020: the account's one trial as plain data, right after the account; the key is
  # absent when there is none. The state is the word the product shows, in the account's language.
  defp trial_section(user) do
    case Trials.export(user) do
      nil ->
        []

      trial ->
        [
          {"trial",
           object([
             {"origin", Atom.to_string(trial.origin)},
             {"starts_at", timestamp(trial.starts_at)},
             {"ends_at", timestamp(trial.ends_at)},
             {"state", state_word(trial.state, user)},
             {"converted_at", trial.converted_at && timestamp(trial.converted_at)}
           ])}
        ]
    end
  end

  defp state_word(state, user) do
    Gettext.with_locale(FretmonkWeb.Gettext, Languages.gettext_locale(user.locale), fn ->
      case state do
        :running -> gettext("trial.state.running")
        :paused -> gettext("trial.state.paused")
        :converted -> gettext("trial.state.converted")
        :ended -> gettext("trial.state.ended")
      end
    end)
  end

  # --- billing -----------------------------------------------------------------------------

  @subscription_keys ~w(plan state currency amount started_at current_period_end next_charge_at
                        cancel_effective_at ended_at ended_reason scheduled_switch)a
  @payment_keys ~w(paid_at amount currency plan method state covers_from covers_until)a
  @switch_keys ~w(to_plan amount currency effective_at)a

  # Spec 071, FR-021: the subscription and every payment as plain data; `Billing.export/1` never
  # carries the card's short form, a company reference or a Pix code, and none is added here.
  defp billing(user) do
    %{subscriptions: subscriptions, payments: payments} = Billing.export(user)

    object([
      {"subscriptions", Enum.map(subscriptions, &subscription_entry/1)},
      {"payments", Enum.map(payments, &ordered(&1, @payment_keys))}
    ])
  end

  defp subscription_entry(subscription) do
    subscription
    |> Map.update!(:scheduled_switch, fn
      nil -> nil
      switch -> ordered(switch, @switch_keys)
    end)
    |> ordered(@subscription_keys)
  end

  defp ordered(map, keys),
    do: object(for key <- keys, do: {Atom.to_string(key), Map.fetch!(map, key)})

  # --- account -----------------------------------------------------------------------------

  defp account(scope, user) do
    object([
      {"name", user.name},
      {"email", user.email},
      {"photo_url", user.photo_url},
      {"language", user.locale},
      {"theme", Atom.to_string(user.theme)},
      {"session_end_animation", user.animate_session_end},
      {"sign_in_methods", sign_in_methods(scope)},
      {"tier", Atom.to_string(user.tier)},
      {"created_at", timestamp(user.inserted_at)},
      {"reminders", reminders(user)}
    ])
  end

  # FR-036: one entry per connected method, in the fixed order Google, Email. The provider
  # identity (`sub`) never leaves the database.
  defp sign_in_methods(scope) do
    for method <- SignInMethods.list(scope) do
      object([
        {"kind", Atom.to_string(method.kind)},
        {"email", method.email},
        {"added_at", timestamp(method.added_at)}
      ])
    end
  end

  defp reminders(user) do
    with %{} = reminders <- Reminders.export(user) do
      object([
        {"enabled", reminders.enabled},
        {"time_of_day", reminders.time_of_day},
        {"time_zone", reminders.time_zone},
        {"stopped_for_rejections", reminders.stopped_for_rejections}
      ])
    end
  end

  # --- exercises ---------------------------------------------------------------------------

  defp load_exercises(user) do
    from(e in Exercise,
      where: e.user_id == ^user.id,
      order_by: [asc: e.name_key, asc: e.inserted_at, asc: e.id],
      preload: [:clips, :audio_items]
    )
    |> Repo.all()
  end

  defp exercise(e, user) do
    object([
      {"id", e.id},
      {"name", e.name},
      {"category", Atom.to_string(e.category)},
      {"default_duration_minutes", e.default_duration_minutes},
      {"default_start_bpm", e.default_start_bpm},
      {"default_target_bpm", e.default_target_bpm},
      {"instructions", e.instructions || ""},
      {"tuning", Atom.to_string(e.tuning)},
      {"tablature", tablature(List.first(e.tablatures))},
      {"tablatures", e.tablatures |> Enum.with_index(1) |> Enum.map(&tablature_entry/1)},
      {"fretboard", e.fretboard},
      {"chords", e.chords},
      {"chord_label_mode", Atom.to_string(e.chord_label_mode)},
      {"video_clips", Enum.map(e.clips, &clip/1)},
      {"audio_links", Enum.map(e.audio_items, &audio_link/1)},
      {"origin", origin(e.source_title, e.source_author, user)},
      {"created_at", timestamp(e.inserted_at)},
      {"updated_at", timestamp(e.updated_at)}
    ])
  end

  # The first tablature in its 021 shape, kept so readers of `format_version` 1 keep working.
  defp tablature(tab) do
    object([
      {"time_signature", tab.signature},
      {"measures", tab.measures},
      {"notes", Enum.map(tab.notes, &tab_note/1)}
    ])
  end

  defp tablature_entry({tab, position}) do
    object([
      {"position", position},
      {"label", tab.label},
      {"tempo_hint", tab.tempo_hint},
      {"time_signature", tab.signature},
      {"measures", tab.measures},
      {"notes", Enum.map(tab.notes, &tab_note/1)}
    ])
  end

  defp tab_note(note) do
    object([
      {"string", note.string},
      {"position", note.position},
      {"fret", note.fret},
      {"muted", note.muted},
      {"technique", note.technique}
    ])
  end

  defp clip(clip) do
    object([
      {"position", clip.position},
      {"name", clip.name},
      {"video_url", YouTubeLink.watch_url(clip.video_id)},
      {"start_seconds", clip.start_seconds},
      {"end_seconds", clip.end_seconds},
      {"loop", clip.loop}
    ])
  end

  defp audio_link(item) do
    object([
      {"position", item.position},
      {"name", item.name},
      {"url", item.url},
      {"kind", Atom.to_string(item.kind)},
      {"start_seconds", item.start_seconds},
      {"end_seconds", item.end_seconds},
      {"loop", item.loop}
    ])
  end

  # The author is written as the product shows it: the stored code "team" through its
  # catalog text, in the account language (R-05).
  defp origin(_title, nil, _user), do: nil

  defp origin(title, author, user) do
    object([{"title", title}, {"author", author_text(author, user)}])
  end

  defp author_text("team", user) do
    Gettext.with_locale(FretmonkWeb.Gettext, Languages.gettext_locale(user.locale), fn ->
      gettext("gallery.author.team")
    end)
  end

  defp author_text(author, _user), do: author

  # --- plans -------------------------------------------------------------------------------

  defp plans(scope, user) do
    ranks = Fretmonk.Plans.plan_ranks(scope)

    plans =
      Repo.all(
        from(p in Plan, where: p.user_id == ^user.id, order_by: [asc: p.inserted_at, asc: p.id])
      )

    blocks = blocks_by_plan(user, Enum.map(plans, & &1.id))

    Enum.map(plans, fn plan ->
      object([
        {"id", plan.id},
        {"name", plan.name},
        {"active", plan.active},
        {"order_position", Map.get(ranks, plan.id)},
        {"origin_kind", Atom.to_string(plan.origin)},
        {"origin", origin(plan.source_title, plan.source_author, user)},
        {"created_at", timestamp(plan.inserted_at)},
        {"blocks", Enum.map(Map.get(blocks, plan.id, []), &block(&1, user))}
      ])
    end)
  end

  # Blocks of the user's plans with their exercise's name; template names follow the
  # account's content language as on the Plan screen (R-09).
  defp blocks_by_plan(_user, []), do: %{}

  defp blocks_by_plan(user, plan_ids) do
    rows =
      Repo.all(
        from(b in Block,
          left_join: e in Exercise,
          on: e.id == b.exercise_id,
          where: b.plan_id in ^plan_ids,
          order_by: [asc: b.day, asc: b.position, asc: b.id],
          select: {b, %{id: e.id, name: e.name, team_key: e.team_key, user_id: e.user_id}}
        )
      )

    {blocks, exercises} = Enum.unzip(rows)
    language = Languages.content(user.locale)

    exercises =
      exercises
      |> Enum.map(&Map.put(&1, :exists?, not is_nil(&1.id)))
      |> localize_present(language)

    blocks
    |> Enum.zip(exercises)
    |> Enum.group_by(fn {block, _exercise} -> block.plan_id end)
  end

  defp localize_present(exercises, language) do
    present = Enum.filter(exercises, & &1.exists?)
    localized = present |> Templates.localize(language) |> Enum.map(&{&1.id, &1}) |> Map.new()

    Enum.map(exercises, fn
      %{exists?: true, id: id} -> Map.fetch!(localized, id)
      other -> other
    end)
  end

  defp block({block, exercise}, user) do
    object([
      {"weekday", block.day},
      {"weekday_name", weekday_name(block.day)},
      {"position", block.position},
      {"exercise_name", exercise.name},
      {"exercise_id", if(exercise.user_id == user.id, do: exercise.id)},
      {"duration_minutes", block.duration_minutes},
      {"start_bpm", block.start_bpm},
      {"target_bpm", block.target_bpm},
      {"tools", block.tools |> Tool.readable() |> Enum.map(&Atom.to_string/1)},
      {"notes", block.notes || ""}
    ])
  end

  # --- publications ------------------------------------------------------------------------

  # What the user shared, of any status, and how far it reaches (FR-015b). The snapshot is not
  # repeated: the plans section already exports the source plan.
  defp publications(user) do
    Repo.all(
      from(p in Publication,
        where: p.user_id == ^user.id,
        order_by: [asc: p.published_at, asc: p.id]
      )
    )
    |> Enum.map(fn p ->
      object([
        {"id", p.id},
        {"title", p.title},
        {"status", Atom.to_string(p.status)},
        {"reach", Atom.to_string(p.reach)},
        {"made_public_at", p.made_public_at && timestamp(p.made_public_at)},
        {"published_at", timestamp(p.published_at)}
      ])
    end)
  end

  # --- tempo log and sessions --------------------------------------------------------------

  defp tempo_log(user, own_ids) do
    Repo.all(
      from(t in TempoEntry,
        where: t.user_id == ^user.id and is_nil(t.deleted_at),
        order_by: [asc: t.logged_at, asc: t.inserted_at, asc: t.id]
      )
    )
    |> Enum.map(fn t ->
      object([
        {"exercise_name", t.exercise_name},
        {"exercise_id",
         if(t.exercise_id && MapSet.member?(own_ids, t.exercise_id), do: t.exercise_id)},
        {"bpm", t.bpm},
        {"logged_at", timestamp(t.logged_at)}
      ])
    end)
  end

  defp sessions(user) do
    Repo.all(
      from(s in CompletedSession,
        left_join: p in Plan,
        on: p.id == s.plan_id and p.user_id == s.user_id,
        where: s.user_id == ^user.id,
        order_by: [asc: s.date, asc: s.inserted_at, asc: s.id],
        select: {s, p.name}
      )
    )
    |> Enum.map(fn {s, plan_name} ->
      object([
        {"date", Date.to_iso8601(s.date)},
        {"weekday", s.weekday},
        {"weekday_name", weekday_name(s.weekday)},
        {"minutes", s.minutes},
        {"block_count", s.block_count},
        {"plan_name", plan_name}
      ])
    end)
  end

  # --- helpers -----------------------------------------------------------------------------

  defp object(pairs), do: Jason.OrderedObject.new(pairs)

  defp weekday_name(day), do: Enum.at(@weekdays, day - 1)

  defp timestamp(%DateTime{} = at) do
    at
    |> DateTime.shift_zone!("Etc/UTC")
    |> DateTime.truncate(:second)
    |> DateTime.to_iso8601()
  end
end
