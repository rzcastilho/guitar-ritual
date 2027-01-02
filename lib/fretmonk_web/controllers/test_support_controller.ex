# Compiled only where the test-only routes exist (test, e2e; FR-019).
if Application.compile_env(:fretmonk, :test_routes, false) do
  defmodule FretmonkWeb.TestSupportController do
    @moduledoc """
    Test-only endpoints that drive server state for the Playwright suite
    (contracts/http-routes.md).
    """
    use FretmonkWeb, :controller

    import Ecto.Query

    alias Fretmonk.Accounts.{SignInMethodProof, SignInMonitor, User, UserSession}

    alias Fretmonk.Exercises.{
      AudioItem,
      Chords,
      Exercise,
      FaultInjection,
      Fretboard,
      NameKey,
      TabVariation,
      Tablature,
      VideoClip
    }

    alias Fretmonk.{Entitlements, Plans, Practice}
    alias Fretmonk.Metrics.FeatureUse
    alias Fretmonk.Plans.Block
    alias Fretmonk.Repo
    alias Fretmonk.Reminders.FakeMailbox
    alias Fretmonk.Reminders.Workers.{Deliver, Dispatch}
    alias FretmonkWeb.TestSupport.{FixedClock, ReportChannel}

    @seed_tools %{
      "metronome" => :metronome,
      "tuner" => :tuner,
      "fretboard_scales" => :fretboard_scales,
      "recorder" => :recorder,
      "note_reader" => :note_reader
    }

    @video_id_format ~r/\A[A-Za-z0-9_-]{11}\z/
    @categories ~w(provider_error rejected account_error)
    @max_count 1_000
    @max_seed_count 5_000

    @doc "`POST /__test__/sign-in-failures`: records `count` failures of `category`."
    def sign_in_failures(conn, %{"count" => count, "category" => category})
        when category in @categories do
      case Integer.parse(count) do
        {count, ""} when count in 1..@max_count ->
          category = String.to_existing_atom(category)
          for _ <- 1..count, do: SignInMonitor.record_failure(category)
          send_resp(conn, :no_content, "")

        _ ->
          send_resp(conn, :bad_request, "")
      end
    end

    def sign_in_failures(conn, _params), do: send_resp(conn, :bad_request, "")

    @doc """
    `POST /__test__/session/age`: moves this browser's session `minutes` into the
    past (`UserSession.last_active_at` and `User.last_access_at`).
    """
    def age_session(conn, %{"minutes" => minutes}) do
      with {minutes, ""} when minutes > 0 <- Integer.parse(minutes),
           token when is_binary(token) <- get_session(conn, :user_token),
           hash = :crypto.hash(:sha256, token),
           %UserSession{} = session <- Repo.get_by(UserSession, token_hash: hash) do
        seconds = -minutes * 60

        Repo.update_all(from(s in UserSession, where: s.id == ^session.id),
          set: [last_active_at: DateTime.add(session.last_active_at, seconds)]
        )

        Repo.update_all(
          from(u in User, where: u.id == ^session.user_id and not is_nil(u.last_access_at)),
          set: [
            last_access_at:
              dynamic(
                [u],
                fragment(
                  "? + ? * interval '1 second'",
                  u.last_access_at,
                  type(^seconds, :integer)
                )
              )
          ]
        )

        send_resp(conn, :no_content, "")
      else
        _ -> send_resp(conn, :bad_request, "")
      end
    end

    @doc """
    `POST /__test__/sign-in-methods/age-proofs`: moves every pending sign-in method proof's
    `expires_at` into the past, so the next use finds it expired (spec 067).
    """
    def age_proofs(conn, _params) do
      past = DateTime.add(Fretmonk.Clock.utc_now(), -60, :second)
      Repo.update_all(SignInMethodProof, set: [expires_at: past])
      send_resp(conn, :no_content, "")
    end

    @doc """
    `POST /__test__/sign-in-methods/fail-notices`: the capture mailbox refuses every send, so the
    change notices fail while the change itself goes through (spec 067, FR-031). The existing
    `POST /__test__/reminders/mailbox/recover` ends it.
    """
    def fail_notices(conn, _params) do
      FakeMailbox.fail()
      send_resp(conn, :no_content, "")
    end

    @doc """
    `POST /__test__/exercises/seed`: inserts `count` exercises named `<prefix> 001`, …
    for the signed-in user.
    """
    def seed_exercises(conn, %{"count" => count} = params) do
      prefix = Map.get(params, "prefix", "Exercise")

      with {count, ""} when count in 1..@max_seed_count <- Integer.parse(count),
           %{user: %User{id: user_id}} <- conn.assigns[:current_scope] do
        now = DateTime.utc_now()

        rows =
          for n <- 1..count do
            name = "#{prefix} #{n |> Integer.to_string() |> String.pad_leading(3, "0")}"

            %{
              id: Ecto.UUID.generate(),
              user_id: user_id,
              name: name,
              name_key: NameKey.normalize(name),
              category: :technique,
              default_duration_minutes: 15,
              default_start_bpm: 60,
              default_target_bpm: 120,
              instructions: "",
              lock_version: 1,
              inserted_at: now,
              updated_at: now
            }
          end

        rows
        |> Enum.chunk_every(1_000)
        |> Enum.each(&Repo.insert_all(Exercise, &1))

        send_resp(conn, :no_content, "")
      else
        _ -> send_resp(conn, :bad_request, "")
      end
    end

    # Arms a seam for the signed-in user only, so specs running in parallel cannot consume
    # each other's fault; with nobody signed in the seam is armed for everyone.
    defp arm(conn, key) do
      case conn.assigns[:current_scope] do
        %{user: %User{id: user_id}} -> FaultInjection.fail_next!(key, user_id)
        _ -> FaultInjection.fail_next!(key)
      end
    end

    defp arm_delay(conn, key, ms) do
      case conn.assigns[:current_scope] do
        %{user: %User{id: user_id}} -> FaultInjection.delay_next!(key, user_id, ms)
        _ -> FaultInjection.delay_next!(key, ms)
      end
    end

    @doc "`POST /__test__/exercises/fail-next-save`: the next exercise save fails once."
    def fail_next_save(conn, _params) do
      arm(conn, :exercise_save)
      send_resp(conn, :no_content, "")
    end

    @doc "`POST /__test__/exercises/fail-next-delete`: the next exercise deletion fails once."
    def fail_next_delete(conn, _params) do
      arm(conn, :exercise_delete)
      send_resp(conn, :no_content, "")
    end

    @doc "`POST /__test__/plans/fail-next-change`: the next plan change fails once."
    def fail_next_plan_change(conn, _params) do
      arm(conn, :plan_change)
      send_resp(conn, :no_content, "")
    end

    @doc """
    `POST /__test__/public-plan-limiter/exhaust` (params `address`, optional `bucket`, `plan_page`
    by default or `gallery_list`): records the limit's worth of openings in that bucket for that
    client address, so its next opening there is refused (specs 059 FR-023, 060 FR-021).
    """
    def exhaust_public_plan_limit(conn, %{"address" => address} = params) do
      with {:ok, ip} <- :inet.parse_address(String.to_charlist(address)),
           {:ok, bucket} <- limiter_bucket(params["bucket"]) do
        :ok = FretmonkWeb.PublicPlanLimiter.exhaust(bucket, ip)
        send_resp(conn, :no_content, "")
      else
        _ -> send_resp(conn, :unprocessable_entity, "")
      end
    end

    defp limiter_bucket(nil), do: {:ok, :plan_page}
    defp limiter_bucket("plan_page"), do: {:ok, :plan_page}
    defp limiter_bucket("gallery_list"), do: {:ok, :gallery_list}
    defp limiter_bucket(_), do: :error

    @doc """
    `POST /__test__/locale/pseudo`: turns the `qps-ploc` pseudo-language on for this browser's
    session (the pt-BR text 40% longer), so layout specs can check longer strings.
    """
    def set_pseudo_locale(conn, _params) do
      conn
      |> put_session("pseudo_locale", "qps-ploc")
      |> send_resp(:no_content, "")
    end

    @doc "`POST /__test__/account/fail-next-locale-save`: the next language save fails once."
    def fail_next_locale_save(conn, _params) do
      arm(conn, :locale_save)
      send_resp(conn, :no_content, "")
    end

    @doc "`POST /__test__/account/fail-next-theme-save`: the next theme save fails once."
    def fail_next_theme_save(conn, _params) do
      arm(conn, :theme_save)
      send_resp(conn, :no_content, "")
    end

    @max_delay_ms 15_000

    @doc "`POST /__test__/account/fail-next-export`: the next data export fails once."
    def fail_next_export(conn, _params) do
      arm(conn, :data_export)
      send_resp(conn, :no_content, "")
    end

    @doc "`POST /__test__/account/delay-next-export?ms=N`: the next data export waits `N` ms first."
    def delay_next_export(conn, %{"ms" => ms}) do
      case Integer.parse(to_string(ms)) do
        {ms, ""} when ms in 0..@max_delay_ms ->
          arm_delay(conn, :data_export, ms)
          send_resp(conn, :no_content, "")

        _ ->
          send_resp(conn, :unprocessable_entity, "")
      end
    end

    def delay_next_export(conn, _params), do: send_resp(conn, :unprocessable_entity, "")

    @doc "`POST /__test__/account/fail-next-delete`: the next account deletion fails once, after the delete."
    def fail_next_account_delete(conn, _params) do
      arm(conn, :account_delete)
      send_resp(conn, :no_content, "")
    end

    @doc "`POST /__test__/account/delay-next-delete?ms=N`: the next account deletion waits `N` ms inside its transaction."
    def delay_next_account_delete(conn, %{"ms" => ms}) do
      case Integer.parse(to_string(ms)) do
        {ms, ""} when ms in 0..@max_delay_ms ->
          arm_delay(conn, :account_delete, ms)
          send_resp(conn, :no_content, "")

        _ ->
          send_resp(conn, :unprocessable_entity, "")
      end
    end

    def delay_next_account_delete(conn, _params), do: send_resp(conn, :unprocessable_entity, "")

    @doc """
    `POST /__test__/plans/fail-next-copy` `{"step": "exercises" | "plan" | "blocks"}`: the next
    ready-made plan copy fails once after that step.
    """
    def fail_next_copy(conn, %{"step" => step}) when step in ~w(exercises plan blocks) do
      arm(conn, :"plan_copy_#{step}")
      send_resp(conn, :no_content, "")
    end

    def fail_next_copy(conn, _params), do: send_resp(conn, :bad_request, "")

    @doc """
    `POST /__test__/plans/seed-copies` `{"count": 0..10}`: records `count` committed `copy`
    requests, dated now, for the signed-in user.
    """
    def seed_copies(conn, params) do
      with %{user: %User{id: user_id}} <- conn.assigns[:current_scope],
           {count, ""} when count in 0..10 <- Integer.parse(to_string(params["count"])) do
        now = DateTime.utc_now()

        rows =
          for _ <- 1..count//1 do
            %{id: Ecto.UUID.generate(), user_id: user_id, action: "copy", inserted_at: now}
          end

        if rows != [], do: Repo.insert_all(Plans.Change, rows)
        send_resp(conn, :no_content, "")
      else
        _ -> send_resp(conn, :bad_request, "")
      end
    end

    @doc """
    `POST /__test__/publications/signed-in-only` `{"plan_id": id}`: sets the signed-in user's
    publication of that plan back to "signed-in users only" (reach `signed_in`, no
    `made_public_at`), as a publication made before feature 059 reads. The product itself has no
    action that narrows reach (FR-014).
    """
    def signed_in_only(conn, params) do
      with %{user: %User{id: user_id}} <- conn.assigns[:current_scope],
           {:ok, plan_id} <- Ecto.UUID.cast(params["plan_id"]),
           {1, _} <-
             Repo.update_all(
               from(p in Fretmonk.Publications.Publication,
                 where: p.user_id == ^user_id and p.source_plan_id == ^plan_id
               ),
               set: [reach: :signed_in, made_public_at: nil]
             ) do
        send_resp(conn, :no_content, "")
      else
        _ -> send_resp(conn, :bad_request, "")
      end
    end

    @doc "`POST /__test__/practice/fail-next-fact`: the next practice fact fails once (503)."
    def fail_next_practice_fact(conn, _params) do
      arm(conn, :practice_fact)
      send_resp(conn, :no_content, "")
    end

    @doc "`POST /__test__/metrics/fail-next-feature-use`: the next feature-use write answers 503 once."
    def fail_next_feature_use(conn, _params) do
      arm(conn, :feature_use_write)
      send_resp(conn, :no_content, "")
    end

    @doc """
    `GET /__test__/metrics/feature-use`: the feature-use rows of the signed-in account only, as
    `[%{feature, date, mine: true}]`; no id is returned.
    """
    def feature_use(conn, _params) do
      case conn.assigns[:current_scope] do
        %{user: %User{id: user_id}} ->
          rows =
            Repo.all(
              from(f in FeatureUse,
                where: f.account_id == ^user_id,
                order_by: [f.date, f.feature],
                select: {f.feature, f.date}
              )
            )

          json(
            conn,
            for {feature, date} <- rows do
              %{feature: Atom.to_string(feature), date: Date.to_iso8601(date), mine: true}
            end
          )

        _ ->
          send_resp(conn, :bad_request, "")
      end
    end

    @load_screens ~w(exercises plan practice progress)

    @doc "`POST /__test__/loads/fail-next`: the next load of `screen` fails once."
    def fail_next_load(conn, %{"screen" => screen}) when screen in @load_screens do
      arm(conn, {:load, screen})
      send_resp(conn, :no_content, "")
    end

    def fail_next_load(conn, _params), do: send_resp(conn, :unprocessable_entity, "")

    @doc "`POST /__test__/loads/delay-next`: the next load of `screen` sleeps `ms` once."
    def delay_next_load(conn, %{"screen" => screen, "ms" => ms}) when screen in @load_screens do
      case Integer.parse(to_string(ms)) do
        {ms, ""} when ms in 0..@max_delay_ms ->
          arm_delay(conn, {:load, screen}, ms)
          send_resp(conn, :no_content, "")

        _ ->
          send_resp(conn, :unprocessable_entity, "")
      end
    end

    def delay_next_load(conn, _params), do: send_resp(conn, :unprocessable_entity, "")

    @doc """
    `GET /__test__/practice/sessions?date=YYYY-MM-DD`: the signed-in user's completed
    session records of that day.
    """
    def practice_sessions(conn, %{"date" => date}) do
      with {:ok, date} <- Date.from_iso8601(date),
           %{} = scope <- conn.assigns[:current_scope] do
        sessions =
          for s <- Practice.list_sessions(scope, date) do
            %{
              id: s.id,
              date: Date.to_iso8601(s.date),
              weekday: s.weekday,
              minutes: s.minutes,
              block_count: s.block_count
            }
          end

        json(conn, sessions)
      else
        _ -> send_resp(conn, :bad_request, "")
      end
    end

    def practice_sessions(conn, _params), do: send_resp(conn, :bad_request, "")

    @doc """
    `POST /__test__/practice/sessions/seed`: inserts one completed session per date for the
    signed-in user (no plan, ten minutes, one block).

    Params: `dates`, a list of ISO-8601 dates (form-encoded as `dates[0]`, `dates[1]`, …).
    """
    def seed_practice_sessions(conn, params) do
      dates = params |> Map.get("dates", []) |> seed_group_list()

      with %{user: %User{id: user_id}} <- conn.assigns[:current_scope],
           true <- is_list(dates) and dates != [],
           {:ok, parsed} <- parse_session_dates(dates) do
        now = DateTime.utc_now()

        rows =
          for date <- parsed do
            %{
              id: Ecto.UUID.generate(),
              user_id: user_id,
              plan_id: nil,
              date: date,
              weekday: Date.day_of_week(date),
              minutes: 10,
              block_count: 1,
              inserted_at: now
            }
          end

        Repo.insert_all(Fretmonk.Practice.CompletedSession, rows)
        send_resp(conn, :no_content, "")
      else
        _ -> send_resp(conn, :bad_request, "")
      end
    end

    defp parse_session_dates(dates) do
      Enum.reduce_while(dates, {:ok, []}, fn
        value, {:ok, acc} when is_binary(value) ->
          case Date.from_iso8601(value) do
            {:ok, date} -> {:cont, {:ok, [date | acc]}}
            _ -> {:halt, :error}
          end

        _value, _acc ->
          {:halt, :error}
      end)
      |> case do
        {:ok, parsed} -> {:ok, Enum.reverse(parsed)}
        :error -> :error
      end
    end

    @doc """
    `GET /__test__/practice/tempo-entries`: every tempo entry of the signed-in user, tombstones
    included.
    """
    def practice_tempo_entries(conn, _params) do
      case conn.assigns[:current_scope] do
        %{} = scope ->
          json(
            conn,
            for t <- Practice.list_tempo_entries(scope) do
              %{
                id: t.id,
                exercise_id: t.exercise_id,
                exercise_name: t.exercise_name,
                bpm: t.bpm,
                logged_at: DateTime.to_iso8601(t.logged_at),
                deleted: t.deleted_at != nil
              }
            end
          )

        _ ->
          send_resp(conn, :bad_request, "")
      end
    end

    @doc """
    `POST /__test__/practice/tempo-entries/seed`: inserts tempo entries for the signed-in user.

    Params: `entries`, a list of `%{"exercise_name", "bpm", "logged_at"}` (ISO-8601, default now).
    An entry is linked to the user's exercise of that exact name when there is one.
    """
    def seed_tempo_entries(conn, params) do
      entries = params |> Map.get("entries", []) |> seed_group_list()

      with %{user: %User{id: user_id}} <- conn.assigns[:current_scope],
           true <- is_list(entries),
           {:ok, rows} <- parse_tempo_seeds(user_id, entries) do
        Repo.insert_all(Fretmonk.Practice.TempoEntry, rows)
        send_resp(conn, :no_content, "")
      else
        _ -> send_resp(conn, :bad_request, "")
      end
    end

    defp parse_tempo_seeds(user_id, entries) do
      now = DateTime.utc_now()

      Enum.reduce_while(entries, {:ok, []}, fn entry, {:ok, acc} ->
        with %{"exercise_name" => name, "bpm" => bpm} <- entry,
             {bpm, ""} when bpm in 40..240 <- Integer.parse(to_string(bpm)),
             {:ok, logged_at} <- seed_logged_at(Map.get(entry, "logged_at"), now) do
          exercise_id =
            Repo.one(
              from(e in Exercise, where: e.user_id == ^user_id and e.name == ^name, select: e.id)
            )

          row = %{
            id: Ecto.UUID.generate(),
            user_id: user_id,
            exercise_id: exercise_id,
            exercise_name: name,
            bpm: bpm,
            logged_at: logged_at,
            deleted_at: nil,
            inserted_at: now,
            updated_at: now
          }

          {:cont, {:ok, [row | acc]}}
        else
          _ -> {:halt, :error}
        end
      end)
    end

    defp seed_logged_at(nil, now), do: {:ok, now}

    defp seed_logged_at(value, _now) when is_binary(value) do
      case DateTime.from_iso8601(value) do
        {:ok, datetime, _offset} -> {:ok, DateTime.add(datetime, 0, :microsecond)}
        _ -> :error
      end
    end

    defp seed_logged_at(_, _now), do: :error

    @doc """
    `POST /__test__/team/identities`: grants a team identity labelled `label` and returns its
    plaintext token (`201 {"token": …}`).
    """
    def grant_team_identity(conn, params) do
      label = if is_binary(params["label"]), do: params["label"], else: "e2e"

      case Fretmonk.Templates.grant_identity(label) do
        {:ok, _identity, token} -> conn |> put_status(:created) |> json(%{token: token})
        {:error, _changeset} -> send_resp(conn, :bad_request, "")
      end
    end

    @doc """
    `POST /__test__/team/identities/revoke` `{"token": …}`: revokes the identity the token belongs to,
    so specs can prove a revoked token is refused (`204`; `404` for an unknown token).
    """
    def revoke_team_identity(conn, %{"token" => token}) do
      with {:ok, identity} <- Fretmonk.Templates.authenticate(token),
           :ok <- Fretmonk.Templates.revoke_identity(identity.id) do
        send_resp(conn, :no_content, "")
      else
        _ -> send_resp(conn, :not_found, "")
      end
    end

    def revoke_team_identity(conn, _params), do: send_resp(conn, :bad_request, "")

    @doc """
    `DELETE /__test__/team/templates`: removes every template, so specs that expect an empty
    library start from one (the e2e `globalSetup` calls it).
    """
    def reset_templates(conn, _params) do
      # Gallery blocks restrict template deletion, so the plans go first.
      Repo.delete_all(Fretmonk.Gallery.ReadyPlan)
      Repo.delete_all(from(e in Exercise, where: is_nil(e.user_id)))
      send_resp(conn, :no_content, "")
    end

    @doc """
    `DELETE /__test__/team/plans`: removes every gallery plan (texts and blocks cascade) and every
    community publication (reports cascade), so specs that count gallery cards start from none. Call it before `DELETE /__test__/team/templates`.
    """
    def reset_plans(conn, _params) do
      Repo.delete_all(Fretmonk.Gallery.ReadyPlan)
      Repo.delete_all(Fretmonk.Publications.Publication)
      send_resp(conn, :no_content, "")
    end

    @doc """
    `POST /__test__/team/starter-plans`: applies `priv/content/templates.json` and
    `priv/content/plans.json` through the team operation as a fresh identity (records written).
    """
    def apply_starter_plans(conn, _params) do
      {:ok, identity, _token} = Fretmonk.Templates.grant_identity("starter content")
      dir = :code.priv_dir(:fretmonk) |> Path.join("content")

      params =
        ["templates.json", "plans.json"]
        |> Enum.map(&(dir |> Path.join(&1) |> File.read!() |> Phoenix.json_library().decode!()))
        |> Enum.reduce(&Map.merge/2)

      case Fretmonk.TeamContent.apply(identity, params) do
        {:ok, results} -> json(conn, results)
        {:error, errors} -> conn |> put_status(:unprocessable_entity) |> json(%{errors: errors})
      end
    end

    @doc """
    `POST /__test__/gallery/seed-many` `{"count": n}`: bulk-inserts `n` listed plans directly
    (performance only; no records, no blocks).
    """
    def seed_many_gallery_plans(conn, %{"count" => count}) do
      case Integer.parse(to_string(count)) do
        {count, ""} when count in 1..@max_seed_count ->
          now = DateTime.utc_now()
          levels = Fretmonk.Gallery.Level.values()
          topics = Fretmonk.Gallery.Topic.values()

          rows =
            for n <- 1..count do
              title = "Seeded plan #{n |> Integer.to_string() |> String.pad_leading(4, "0")}"
              description = "Seeded description #{n}"

              %{
                id: Ecto.UUID.generate(),
                team_key: "seeded-#{n}",
                level: Enum.at(levels, rem(n, 3)),
                topics: [Enum.at(topics, rem(n, length(topics)))],
                listed: true,
                title: title,
                title_key: NameKey.normalize(title),
                description: description,
                search_text: NameKey.normalize(title <> " " <> description),
                study_days: 1,
                weekly_minutes: 30,
                content_digest: :crypto.hash(:sha256, title),
                published_at: DateTime.add(now, -n, :second),
                inserted_at: now,
                updated_at: now
              }
            end

          rows
          |> Enum.chunk_every(1_000)
          |> Enum.each(&Repo.insert_all(Fretmonk.Gallery.ReadyPlan, &1))

          send_resp(conn, :no_content, "")

        _ ->
          send_resp(conn, :bad_request, "")
      end
    end

    def seed_many_gallery_plans(conn, _params), do: send_resp(conn, :bad_request, "")

    @doc """
    `POST /__test__/team/starter-content`: applies `priv/content/templates.json` as a fresh
    identity (the starter content is never applied by seeds or migrations).
    """
    def apply_starter_content(conn, _params) do
      {:ok, identity, _token} = Fretmonk.Templates.grant_identity("starter content")
      body = :fretmonk |> :code.priv_dir() |> Path.join("content/templates.json")
      params = body |> File.read!() |> Phoenix.json_library().decode!()

      case Fretmonk.Templates.apply_batch(identity, params) do
        {:ok, results} -> json(conn, %{results: results})
        {:error, errors} -> conn |> put_status(:unprocessable_entity) |> json(%{errors: errors})
      end
    end

    @doc """
    `POST /__test__/plans/seed`: creates one of the signed-in user's plans with blocks and
    replies `{"plan_id": …}`.

    Params: optional `name` (default "Plan <n>") and `active` (default: true when the user has no
    active plan; answers 422 when it would make a fourth active plan), `blocks`, a list of `%{"day" => 1..7, "count" => 1..30, "duration_minutes" => 5..120}`
    (each group uses its own exercise named `Seeded exercise <day>`, suffixed `(n)` for later groups on the same day), plus optional per-group
    `"instructions"` (exercise), `"notes"`, `"tools"`, `"start_bpm"` and `"target_bpm"` (blocks), and `"clips"` (exercise; `video_id`, `start`, `end`, `name`, `loop`), `"audio"` (exercise; `url`, `start`, `end`, `name`, `kind`) `"tablature"` (exercise; the editor's compact single-object JSON string, read as one unlabeled tablature, with an optional `"tuning"`) or `"tablatures"` (exercise; the editor's compact JSON array, a string or a list) and `"fretboard"` (exercise; the editor's JSON string) and `"chords"` (exercise; a list or the editor's JSON string) and `"chord_label_mode"` (exercise; `notes` or `intervals`). No `blocks` → empty plan.
    """
    def seed_plan(conn, params) do
      groups = params |> Map.get("blocks", []) |> seed_group_list()

      with %{user: %User{id: user_id}} = scope <- conn.assigns[:current_scope],
           true <- is_list(groups),
           {:ok, specs} <- parse_seed_groups(groups),
           :ok <- seed_active_limit(scope, params) do
        plan = insert_seed_plan(scope, params)
        now = DateTime.utc_now()

        for {{day, count, minutes, extras}, index} <- Enum.with_index(specs) do
          earlier_groups =
            specs |> Enum.take(index) |> Enum.filter(fn {d, _, _, _} -> d == day end)

          earlier = length(earlier_groups)
          offset = earlier_groups |> Enum.map(fn {_, c, _, _} -> c end) |> Enum.sum()

          name =
            if earlier == 0,
              do: "Seeded exercise #{day}",
              else: "Seeded exercise #{day} (#{earlier + 1})"

          # Several seeded plans of one user share their exercises by name.
          exercise =
            Repo.get_by(Exercise, user_id: user_id, name_key: NameKey.normalize(name)) ||
              Repo.insert!(
                %Exercise{
                  user_id: user_id,
                  name: name,
                  name_key: NameKey.normalize(name),
                  category: :technique,
                  default_duration_minutes: minutes,
                  default_start_bpm: 60,
                  default_target_bpm: 120,
                  instructions: extras.instructions
                }
                |> seed_tablature(extras.tablature, user_id)
                |> seed_fretboard(extras.fretboard)
                |> seed_chords(extras.chords)
                |> seed_chord_label_mode(extras.chord_label_mode)
              )

          rows =
            for position <- offset..(offset + count - 1) do
              %{
                id: Ecto.UUID.generate(),
                plan_id: plan.id,
                exercise_id: exercise.id,
                day: day,
                position: position,
                duration_minutes: minutes,
                start_bpm: extras.start_bpm,
                target_bpm: extras.target_bpm,
                tools: extras.tools,
                notes: extras.notes,
                inserted_at: now,
                updated_at: now
              }
            end

          Repo.insert_all(Block, rows)
          insert_seed_clips(exercise, extras.clips, now)
          insert_seed_audio(exercise, extras.audio, now)
        end

        json(conn, %{plan_id: plan.id})
      else
        {:limit, :active_plans} -> send_resp(conn, :unprocessable_entity, "")
        _ -> send_resp(conn, :bad_request, "")
      end
    end

    @doc """
    `POST /__test__/plans/seed-many`: creates `count` empty plans (1 up to the account's plan limit) named
    `<prefix> <n>` for the signed-in user, none of them active unless the user had no active
    plan (then the first one is).
    """
    def seed_many_plans(conn, params) do
      with %{user: %User{}} = scope <- conn.assigns[:current_scope],
           {count, ""} <- Integer.parse(to_string(params["count"])),
           true <- count in 1..Entitlements.limit(scope, :plans) do
        prefix = if is_binary(params["prefix"]), do: params["prefix"], else: "Plan"

        ids =
          for n <- 1..count do
            insert_seed_plan(scope, %{"name" => "#{prefix} #{n}"}).id
          end

        json(conn, %{plan_ids: ids})
      else
        _ -> send_resp(conn, :bad_request, "")
      end
    end

    @doc """
    `POST /__test__/tier`: sets `users.tier` of the signed-in test user. Params: `tier`, `free` or
    `pro`. The only place the tier is written (test-only exception, feature 068 data-model.md
    `users.tier`; product code never writes it, FR-023).
    """
    def set_tier(conn, %{"tier" => tier}) when tier in ["free", "pro"] do
      with %{user: %User{id: user_id}} <- conn.assigns[:current_scope] do
        tier = if tier == "free", do: :free, else: :pro
        Repo.update_all(from(u in User, where: u.id == ^user_id), set: [tier: tier])
        send_resp(conn, :no_content, "")
      else
        _ -> send_resp(conn, :bad_request, "")
      end
    end

    def set_tier(conn, _params), do: send_resp(conn, :bad_request, "")

    @doc """
    `POST /__test__/sales`: opens or closes the sales (`open`, `true` or `false`), writing the
    `sales_state` row (spec 070, http-routes.md § 6).
    """
    def set_sales(conn, %{"open" => open}) when open in ["true", "false"] do
      :ok = Fretmonk.Billing.Sales.put(open == "true", "test")
      send_resp(conn, :no_content, "")
    end

    def set_sales(conn, _params), do: send_resp(conn, :bad_request, "")

    @doc """
    `POST /__test__/billing/paid-until`: sets `pro_entitlements.paid_until` of the signed-in
    account (`paid_until`, ISO 8601), so the Pix tail scenarios need no waiting.
    """
    def set_paid_until(conn, %{"paid_until" => paid_until}) when is_binary(paid_until) do
      with %{user: %User{id: user_id}} <- conn.assigns[:current_scope],
           {:ok, at, _offset} <- DateTime.from_iso8601(paid_until),
           {1, _} <-
             Repo.update_all(
               from(e in Fretmonk.Billing.ProEntitlement, where: e.user_id == ^user_id),
               set: [paid_until: DateTime.truncate(at, :second)]
             ) do
        send_resp(conn, :no_content, "")
      else
        _ -> send_resp(conn, :bad_request, "")
      end
    end

    def set_paid_until(conn, _params), do: send_resp(conn, :bad_request, "")

    @doc """
    `POST /__test__/billing/launch/open` (spec 072, contracts/launch-action.md): runs
    `Fretmonk.Billing.Launch.open/1` with `by`, `terms_published` and `test_purchase_passed`
    (booleans, or the strings `"true"`/`"false"`); answers the result as JSON. The one way a browser
    spec reaches the action: no product route does.
    """
    def launch_open(conn, params) do
      opts = [
        by: params["by"],
        terms_published: truthy?(params["terms_published"]),
        test_purchase_passed: truthy?(params["test_purchase_passed"])
      ]

      json(conn, launch_json(Fretmonk.Billing.Launch.open(opts)))
    end

    @doc """
    `POST /__test__/billing/trial-sweep` (spec 072, R-06): runs `TrialSweep` once, at the optional
    `now` (ISO 8601; the real time when absent). Answers the counts of each pass as JSON.
    """
    def trial_sweep(conn, params) do
      now =
        with iso when is_binary(iso) <- params["now"],
             {:ok, at, _offset} <- DateTime.from_iso8601(iso) do
          DateTime.truncate(at, :second)
        else
          _ -> Fretmonk.Clock.utc_now()
        end

      result =
        if Fretmonk.Billing.Sales.open?(),
          do: Fretmonk.Billing.Workers.TrialSweep.sweep(now),
          else: %{granted: 0, noticed: 0, ended: 0}

      json(conn, result)
    end

    @doc "`POST /__test__/billing/launch/close`: runs `Launch.close/1` with `by`; answers JSON."
    def launch_close(conn, params) do
      json(conn, launch_json(Fretmonk.Billing.Launch.close(by: params["by"])))
    end

    @doc """
    `POST /__test__/billing/cancel-in-product`: `{available}` turns the capability flag on or off,
    so a spec can see the opening refuse without it. Restore it with `available: true`.
    """
    def cancel_in_product(conn, %{"available" => available}) do
      Application.put_env(:fretmonk, :cancel_in_product, truthy?(available))
      send_resp(conn, :no_content, "")
    end

    def cancel_in_product(conn, _params), do: send_resp(conn, :bad_request, "")

    defp truthy?(value), do: value in [true, "true"]

    defp launch_json({tag, info}) when is_map(info) do
      %{result: tag, info: Map.new(info, fn {k, v} -> {k, launch_value(v)} end)}
    end

    defp launch_json({:refused, missing}), do: %{result: :refused, missing: missing}

    defp launch_value(%DateTime{} = at), do: DateTime.to_iso8601(at)
    defp launch_value(value), do: value

    @trial_states ~w(running paused ended converted)

    @doc """
    `POST /__test__/billing/trial` (spec 072): puts the signed-in account's trial at an instant
    and a state. Params: `state` (`none` deletes the trial; `running`, `paused`, `ended` or
    `converted` writes it), `starts_at` (ISO 8601, default now; the end is the start plus the
    trial days), `announced` (`true`: a trial of the opening, announced and not dismissed). The tier is recomputed by the one rule (`Fretmonk.Billing.Tier`).
    """
    def set_trial(conn, %{"state" => "none"}) do
      with %{user: %User{id: user_id}} <- conn.assigns[:current_scope] do
        Repo.delete_all(from(t in Fretmonk.Billing.Trial, where: t.user_id == ^user_id))
        Fretmonk.Billing.Tier.apply!(user_id)
        send_resp(conn, :no_content, "")
      else
        _ -> send_resp(conn, :bad_request, "")
      end
    end

    def set_trial(conn, %{"state" => state} = params) when state in @trial_states do
      with %{user: %User{id: user_id}} <- conn.assigns[:current_scope],
           {:ok, starts_at} <- trial_start(params["starts_at"]) do
        state = String.to_existing_atom(state)
        ends_at = DateTime.add(starts_at, Entitlements.trial_days() * 86_400, :second)

        fields = [
          origin: :at_sign_up,
          starts_at: starts_at,
          ends_at: ends_at,
          state: state,
          remaining_seconds: if(state == :paused, do: 86_400),
          converted_at: if(state == :converted, do: starts_at),
          updated_at: DateTime.utc_now(:second)
        ]

        # `announced=true`: the trial is one the opening announced, with its notice not dismissed.
        fields =
          if params["announced"] == "true",
            do:
              Keyword.merge(fields,
                origin: :at_opening,
                announced_at: DateTime.utc_now(:second),
                announcement_email_state: :pending,
                notice_dismissed_at: nil
              ),
            else: fields

        Repo.insert!(
          struct!(Fretmonk.Billing.Trial, [user_id: user_id, inserted_at: starts_at] ++ fields),
          on_conflict: [set: fields],
          conflict_target: [:user_id]
        )

        Fretmonk.Billing.Tier.apply!(user_id)
        send_resp(conn, :no_content, "")
      else
        _ -> send_resp(conn, :bad_request, "")
      end
    end

    def set_trial(conn, _params), do: send_resp(conn, :bad_request, "")

    defp trial_start(nil), do: {:ok, DateTime.utc_now(:second)}

    defp trial_start(value) when is_binary(value) do
      case DateTime.from_iso8601(value) do
        {:ok, at, _offset} -> {:ok, DateTime.truncate(at, :second)}
        _ -> :error
      end
    end

    defp trial_start(_value), do: :error

    @doc """
    `GET /__test__/billing/pix-reminder-link`: the path of the signed-in account's personal Pix
    reminder stop link (`/pro/reminders/off/:token`), giving the account a Pix entitlement when it
    has none, so the conformance audit can open the confirmation page.
    """
    def pix_reminder_link(conn, _params) do
      case conn.assigns[:current_scope] do
        %{user: %User{id: user_id}} ->
          now = DateTime.utc_now(:second)

          Repo.insert!(
            %Fretmonk.Billing.ProEntitlement{
              user_id: user_id,
              paid_until: DateTime.add(now, 3, :day),
              source: :pix,
              pix_reminders_on_at: now
            },
            on_conflict: :nothing
          )

          path = URI.parse(Fretmonk.Billing.pix_reminder_stop_url(user_id)).path
          json(conn, %{"path" => path})

        _none ->
          send_resp(conn, :not_found, "")
      end
    end

    # The payment company's side: compiled only with the simulated payments.
    if Application.compile_env(:fretmonk, :simulated_payments, false) do
      alias Fretmonk.Billing
      alias Fretmonk.Billing.{ProEntitlement, Purchase, RenewalGrace, Subscription}
      alias Fretmonk.Billing.{SubscriptionEmail, SubscriptionEvent}
      alias Fretmonk.Billing.SimulatedProvider.{Store, Webhook}

      @max_delay_s 15

      @doc """
      `POST /__test__/payments/confirm`: the simulator sends the signed event the company would
      send for `purchase_id`. `kind` is `paid`, `refused` or `renewal`; `repeat` sends the same
      event that many times; `delay_s` waits before sending.
      """
      def confirm_payment(conn, %{"purchase_id" => id, "kind" => kind} = params)
          when kind in ["paid", "refused", "renewal"] do
        with %Purchase{} = purchase <- get_purchase(id),
             {:ok, repeat} <- int_param(params["repeat"], 1, 1..10),
             {:ok, delay_s} <- int_param(params["delay_s"], 0, 0..@max_delay_s) do
          if delay_s > 0, do: Process.sleep(delay_s * 1_000)
          for _ <- 1..repeat, do: send_confirmation(kind, purchase)
          send_resp(conn, :no_content, "")
        else
          _ -> send_resp(conn, :unprocessable_entity, "")
        end
      end

      def confirm_payment(conn, _params), do: send_resp(conn, :unprocessable_entity, "")

      defp send_confirmation("paid", %Purchase{method: :pix} = purchase),
        do: Webhook.pay_pix(purchase)

      defp send_confirmation("paid", purchase), do: Webhook.pay_card(purchase)
      defp send_confirmation("refused", purchase), do: Webhook.refuse(purchase)

      defp send_confirmation("renewal", purchase) do
        ref = Webhook.subscription_ref(purchase)

        period_start =
          Repo.one(
            from s in Subscription,
              where: s.provider_subscription_ref == ^ref,
              select: s.current_period_end
          ) || DateTime.utc_now(:second)

        Webhook.renew(purchase, period_start)
      end

      @doc "`POST /__test__/payments/forged`: an event whose signature is not the company's."
      def forge_payment(conn, %{"purchase_id" => id}) do
        case get_purchase(id) do
          %Purchase{} = purchase ->
            Webhook.forge(purchase)
            send_resp(conn, :no_content, "")

          nil ->
            send_resp(conn, :unprocessable_entity, "")
        end
      end

      def forge_payment(conn, _params), do: send_resp(conn, :unprocessable_entity, "")

      @doc """
      `POST /__test__/payments/down`: the company answers every start with an error (`on`). With
      `delay_ms` every call first waits that long, to pass the screen's bounded wait (spec 071,
      FR-022); `on=false` also ends the delay.
      """
      def payments_down(conn, %{"on" => on} = params) when on in ["true", "false"] do
        with {:ok, delay_ms} <- int_param(params["delay_ms"], 0, 0..60_000) do
          Store.set_down(on == "true")
          Store.set_delay(if on == "true", do: delay_ms, else: 0)
          send_resp(conn, :no_content, "")
        else
          _ -> send_resp(conn, :bad_request, "")
        end
      end

      def payments_down(conn, _params), do: send_resp(conn, :bad_request, "")

      @doc "`POST /__test__/payments/expire`: the Pix code of `purchase_id` expires now."
      def expire_payment(conn, %{"purchase_id" => id}) do
        case get_purchase(id) do
          %Purchase{method: :pix} = purchase ->
            past = DateTime.utc_now(:second) |> DateTime.add(-1, :second)

            Repo.update_all(from(p in Purchase, where: p.id == ^purchase.id),
              set: [expires_at: past]
            )

            Billing.expire_pix_codes()
            send_resp(conn, :no_content, "")

          _other ->
            send_resp(conn, :unprocessable_entity, "")
        end
      end

      def expire_payment(conn, _params), do: send_resp(conn, :unprocessable_entity, "")

      # Spec 071 (contracts/http-routes.md § Test-support routes). Each one finds the account by
      # `email`, acts as the company would (events through the real webhook) or moves instants back
      # so a sweep acts now; none of them writes what the product itself decides.

      @doc """
      `POST /__test__/billing/renewal-failed`: the company reports `attempts` (default 1) failed
      charges of the renewal that is next due (`invoice.payment_failed`).
      """
      def billing_renewal_failed(conn, %{"email" => email} = params) do
        with {:ok, attempts} <- int_param(params["attempts"], 1, 1..10),
             {:ok, subscription, purchase} <- find_subscription(email),
             %DateTime{} = due_at <- open_due_at(subscription) do
          for attempt <- 1..attempts, do: Webhook.payment_failed(purchase, due_at, attempt)
          send_resp(conn, :no_content, "")
        else
          _ -> send_resp(conn, :unprocessable_entity, "")
        end
      end

      def billing_renewal_failed(conn, _params), do: send_resp(conn, :unprocessable_entity, "")

      @doc """
      `POST /__test__/billing/renewal-paid`: the company reports the renewal paid: the retry of the
      open grace worked, or the next period was charged (`invoice.paid`).
      """
      def billing_renewal_paid(conn, %{"email" => email}) do
        with {:ok, subscription, purchase} <- find_subscription(email),
             %DateTime{} = due_at <- open_due_at(subscription) do
          Webhook.renew(purchase, due_at, DateTime.utc_now(), switch_terms(subscription, due_at))
          send_resp(conn, :no_content, "")
        else
          _ -> send_resp(conn, :unprocessable_entity, "")
        end
      end

      def billing_renewal_paid(conn, _params), do: send_resp(conn, :unprocessable_entity, "")

      @doc """
      `POST /__test__/billing/advance`: moves the account's instants back until `to` (`period_end`
      or `grace_end`) has just passed, then runs the sweeps. A subscription that was cancelled at
      period end also gets the company's `customer.subscription.deleted`.
      """
      def billing_advance(conn, %{"email" => email, "to" => to})
          when to in ["period_end", "grace_end"] do
        with {:ok, subscription, purchase} <- find_subscription(email) do
          shift_back(subscription, to)

          if to == "period_end" and subscription.cancel_effective_at,
            do: Webhook.subscription_deleted(purchase)

          # The grace sweep first: it ends the subscription, so Pro's end finds the reason.
          run_sweep(Fretmonk.Billing.Workers.ExpireRenewalGraces)
          Billing.end_paid_periods()
          send_resp(conn, :no_content, "")
        else
          _ -> send_resp(conn, :unprocessable_entity, "")
        end
      end

      def billing_advance(conn, _params), do: send_resp(conn, :unprocessable_entity, "")

      @doc """
      `POST /__test__/billing/card-change`: the owner finished the company's card page: `accepted`
      (the card's `last4`, default 4242) sends `checkout.session.completed`; `refused` and
      `abandoned` send `checkout.session.expired`, nothing changes.
      """
      def billing_card_change(conn, %{"session_ref" => ref, "outcome" => outcome} = params)
          when outcome in ["accepted", "refused", "abandoned"] do
        with %{kind: :setup, subscription_ref: sub_ref} = session <- Store.get_session(ref),
             %Subscription{purchase_id: purchase_id} <-
               Repo.get_by(Subscription, provider_subscription_ref: sub_ref),
             %Purchase{} = purchase <- Repo.get(Purchase, purchase_id),
             last4 = params["last4"] || "4242",
             true <- last4 =~ ~r/\A[0-9]{4}\z/ do
          if outcome == "accepted" do
            Store.put_session(ref, Map.put(session, :card, %{brand: "visa", last4: last4}))
            Webhook.setup_completed(purchase, ref)
          else
            Webhook.setup_expired(purchase, ref)
          end

          send_resp(conn, :no_content, "")
        else
          _ -> send_resp(conn, :unprocessable_entity, "")
        end
      end

      def billing_card_change(conn, _params), do: send_resp(conn, :unprocessable_entity, "")

      @doc """
      `POST /__test__/billing/state-mismatch`: the company's copy of the subscription stops
      agreeing with the row (its cancel flag is the opposite), so a refresh must correct the row.
      """
      def billing_state_mismatch(conn, %{"email" => email}) do
        with {:ok, subscription, _purchase} <- find_subscription(email) do
          Store.put_subscription(subscription.provider_subscription_ref, %{
            cancel_at_period_end: is_nil(subscription.cancel_effective_at),
            current_period_end: subscription.current_period_end
          })

          send_resp(conn, :no_content, "")
        else
          _ -> send_resp(conn, :unprocessable_entity, "")
        end
      end

      def billing_state_mismatch(conn, _params), do: send_resp(conn, :unprocessable_entity, "")

      @doc """
      `GET /__test__/billing/emails?email=`: how many subscription emails of each kind were sent
      to the account (`{"emails": {"cancellation_confirmed": 1}}`), to prove "once".
      """
      def billing_emails(conn, %{"email" => email}) do
        case Repo.get_by(User, email: email) do
          %User{id: user_id} ->
            counts =
              Repo.all(
                from e in SubscriptionEvent,
                  where: e.user_id == ^user_id and not is_nil(e.email_sent_at),
                  group_by: e.kind,
                  select: {e.kind, count(e.id)}
              )
              |> Map.new(fn {kind, n} -> {SubscriptionEmail.for_event(kind) || kind, n} end)
              |> Map.merge(other_billing_emails(user_id))

            json(conn, %{emails: counts})

          nil ->
            send_resp(conn, :not_found, "")
        end
      end

      def billing_emails(conn, _params), do: send_resp(conn, :unprocessable_entity, "")

      # The payment confirmation of 070 and the two trial emails of 072, counted by the instant or
      # state the delivery workers write (spec 072, US4: a purchase on a trial sends the one).
      defp other_billing_emails(user_id) do
        confirmations =
          Repo.aggregate(
            from(p in Fretmonk.Billing.Payment,
              where: p.user_id == ^user_id and not is_nil(p.confirmation_email_sent_at)
            ),
            :count
          )

        trial = Repo.get(Fretmonk.Billing.Trial, user_id)

        %{
          "payment_confirmation" => confirmations,
          "trial_announcement" =>
            if(trial && trial.announcement_email_state == :sent, do: 1, else: 0),
          "trial_ending" => if(trial && trial.ending_email_state == :sent, do: 1, else: 0)
        }
      end

      @doc """
      `GET /__test__/billing/company-calls`: how many cancellations the simulated company received
      (`cancels`) and how many `cancel_pending` issues exist (`cancel_pending`), to prove that a
      deleted account's subscription was cancelled at once, or is being retried (spec 071, US6).
      Counts are node-wide: a spec compares them before and after.
      """
      def billing_company_calls(conn, _params) do
        json(conn, %{
          cancels: length(Store.calls(:cancel_subscription)),
          cancel_pending: length(Billing.list_issues(kind: :cancel_pending))
        })
      end

      defp find_subscription(email) when is_binary(email) do
        with %User{id: user_id} <- Repo.get_by(User, email: email),
             %Subscription{purchase_id: purchase_id} = subscription <-
               Repo.one(
                 from s in Subscription,
                   where: s.user_id == ^user_id,
                   order_by: [desc: s.inserted_at],
                   limit: 1
               ),
             %Purchase{} = purchase <- Repo.get(Purchase, purchase_id) do
          {:ok, subscription, purchase}
        else
          _ -> :error
        end
      end

      # What a switch scheduled for the renewal starting at `due_at` makes the company charge.
      defp switch_terms(%Subscription{id: id}, due_at) do
        Repo.one(
          from s in Fretmonk.Billing.PlanSwitch,
            where:
              s.subscription_id == ^id and s.state == :scheduled and s.effective_at == ^due_at,
            select: %{plan: s.to_plan, amount: s.amount, currency: s.currency}
        ) || %{}
      end

      # The renewal that is due: the open grace's, else the period end of the subscription.
      defp open_due_at(%Subscription{id: id, current_period_end: period_end}) do
        Repo.one(
          from g in RenewalGrace,
            where: g.subscription_id == ^id and is_nil(g.outcome),
            select: g.due_at
        ) || period_end
      end

      defp shift_back(%Subscription{} = subscription, "period_end") do
        shift_by = shift_seconds(subscription.current_period_end)

        Repo.update_all(from(s in Subscription, where: s.id == ^subscription.id),
          set: [current_period_end: DateTime.add(subscription.current_period_end, -shift_by)]
        )

        # A scheduled switch starts at the period end: it moves with it.
        Repo.update_all(
          from(w in Fretmonk.Billing.PlanSwitch,
            where: w.subscription_id == ^subscription.id and w.state == :scheduled
          ),
          set: [effective_at: DateTime.add(subscription.current_period_end, -shift_by)]
        )

        move_paid_until(subscription.user_id, shift_by)
      end

      defp shift_back(%Subscription{id: id, user_id: user_id}, "grace_end") do
        # An open grace, or one closed by a cancellation (Pro still runs to its end).
        with %RenewalGrace{} = grace <-
               Repo.one(
                 from g in RenewalGrace,
                   where:
                     g.subscription_id == ^id and (is_nil(g.outcome) or g.outcome == :cancelled),
                   order_by: [desc: g.due_at],
                   limit: 1
               ) do
          shift_by = shift_seconds(grace.grace_ends_at)

          Repo.update_all(
            from(s in Subscription, where: s.id == ^id and not is_nil(s.cancel_effective_at)),
            set: [
              cancel_effective_at:
                dynamic(
                  [s],
                  fragment(
                    "? - ? * interval '1 second'",
                    s.cancel_effective_at,
                    type(^shift_by, :integer)
                  )
                )
            ]
          )

          Repo.update_all(from(g in RenewalGrace, where: g.id == ^grace.id),
            set: [
              due_at: DateTime.add(grace.due_at, -shift_by),
              grace_ends_at: DateTime.add(grace.grace_ends_at, -shift_by)
            ]
          )

          move_paid_until(user_id, shift_by)
        end
      end

      # Far enough back that `instant` is one second in the past.
      defp shift_seconds(%DateTime{} = instant),
        do: max(DateTime.diff(instant, DateTime.utc_now(:second)) + 1, 0)

      defp move_paid_until(user_id, shift_by) do
        Repo.update_all(
          from(e in ProEntitlement, where: e.user_id == ^user_id),
          set: [
            paid_until:
              dynamic(
                [e],
                fragment("? - ? * interval '1 second'", e.paid_until, type(^shift_by, :integer))
              )
          ]
        )
      end

      # The per-minute sweeps; one that the product does not have yet is skipped.
      defp run_sweep(worker) do
        if Code.ensure_loaded?(worker), do: apply(worker, :perform, [%Oban.Job{args: %{}}])
      end

      defp get_purchase(id) do
        with {:ok, id} <- Ecto.UUID.cast(id), do: Repo.get(Purchase, id)
      end

      defp int_param(nil, default, _range), do: {:ok, default}

      defp int_param(value, _default, range) when is_binary(value) do
        case Integer.parse(value) do
          {n, ""} -> if n in range, do: {:ok, n}, else: :error
          _ -> :error
        end
      end

      defp int_param(_value, _default, _range), do: :error
    end

    @doc """
    `POST /__test__/seed/exercises`: inserts `count` own exercises for the signed-in user with
    strictly increasing `updated_at` (one second apart, all in the past, so a later edit is the
    newest). Params: `count`, `touch_order` (`asc`, the default, or `desc`), `prefix`. The tier
    limit is bypassed: it models an account that was Pro.
    """
    def seed_free_exercises(conn, params) do
      prefix = if is_binary(params["prefix"]), do: params["prefix"], else: "Seed"
      order = Map.get(params, "touch_order", "asc")

      with {:ok, count} <- seed_int(params["count"], 1..@max_seed_count),
           true <- order in ["asc", "desc"],
           %{user: %User{id: user_id}} <- conn.assigns[:current_scope] do
        now = DateTime.utc_now()

        rows =
          for n <- 1..count do
            name = "#{prefix} #{n |> Integer.to_string() |> String.pad_leading(3, "0")}"
            age = if order == "asc", do: count - n + 1, else: n

            %{
              id: Ecto.UUID.generate(),
              user_id: user_id,
              name: name,
              name_key: NameKey.normalize(name),
              category: :technique,
              default_duration_minutes: 15,
              default_start_bpm: 60,
              default_target_bpm: 120,
              instructions: "",
              lock_version: 1,
              inserted_at: DateTime.add(now, -age, :second),
              updated_at: DateTime.add(now, -age, :second)
            }
          end

        rows |> Enum.chunk_every(1_000) |> Enum.each(&Repo.insert_all(Exercise, &1))
        json(conn, %{exercise_ids: Enum.map(rows, & &1.id)})
      else
        _ -> send_resp(conn, :bad_request, "")
      end
    end

    @doc """
    `POST /__test__/seed/plans`: creates `count` empty plans for the signed-in user, `active` of
    them (the first ones) stored-active, with strictly increasing `updated_at`. Bypasses the tier
    limits to model an account that was Pro. Params: `count`, `active` (default 0), `prefix`.
    """
    def seed_free_plans(conn, params) do
      prefix = if is_binary(params["prefix"]), do: params["prefix"], else: "Seed plan"

      with {:ok, count} <- seed_int(params["count"], 1..@max_count),
           {:ok, active} <- seed_int(Map.get(params, "active", 0), 0..count),
           %{user: %User{id: user_id}} <- conn.assigns[:current_scope] do
        now = DateTime.utc_now()

        ids =
          for n <- 1..count do
            stamp = DateTime.add(now, -(count - n + 1), :second)
            active? = n <= active

            plan =
              Plans.Plan.create_changeset(user_id, "#{prefix} #{n}", active?)
              |> Ecto.Changeset.put_change(:inserted_at, stamp)
              |> Ecto.Changeset.put_change(:updated_at, stamp)
              |> Ecto.Changeset.put_change(:order_position, if(active?, do: n))
              |> Repo.insert!()

            plan.id
          end

        json(conn, %{plan_ids: ids})
      else
        _ -> send_resp(conn, :bad_request, "")
      end
    end

    @doc """
    `POST /__test__/seed/clips`: replaces the clips and tablatures of an exercise of the signed-in
    user with `count` clips and, when `tablatures` is given (1 up to the Pro limit, the column's
    bound), that many tablatures, bypassing the Free limits. Params: `exercise_id`, `count`, `tablatures`.
    """
    def seed_free_clips(conn, params) do
      with {:ok, count} <- seed_int(Map.get(params, "count", 0), 0..@max_count),
           {:ok, tab_count} <- seed_tablature_count(params),
           %{user: %User{id: user_id}} <- conn.assigns[:current_scope],
           id when is_binary(id) <- params["exercise_id"],
           {:ok, _} <- Ecto.UUID.cast(id),
           %Exercise{} = exercise <- Repo.get_by(Exercise, id: id, user_id: user_id) do
        now = DateTime.utc_now()

        Repo.delete_all(from(c in VideoClip, where: c.exercise_id == ^exercise.id))

        rows =
          for n <- 1..count//1 do
            %{
              id: Ecto.UUID.generate(),
              exercise_id: exercise.id,
              position: n - 1,
              video_id: "seedclip" <> String.pad_leading(Integer.to_string(n), 3, "0"),
              start_seconds: 0,
              end_seconds: 10,
              name: "Clip #{n}",
              loop: false,
              inserted_at: now,
              updated_at: now
            }
          end

        Repo.insert_all(VideoClip, rows)

        if tab_count do
          tablatures =
            for n <- 1..tab_count do
              Fretmonk.Exercises.Tablature.default()
              |> Map.merge(%{label: "Tab #{n}", tempo_hint: nil})
              |> TabVariation.from_decoded()
            end

          exercise
          |> Ecto.Changeset.change()
          |> Ecto.Changeset.put_embed(:tablatures, tablatures)
          |> Repo.update!()
        end

        send_resp(conn, :no_content, "")
      else
        _ -> send_resp(conn, :bad_request, "")
      end
    end

    # The column holds 1..8 tablatures (`exercises_tablatures_shape`), the Pro limit; absent leaves
    # the tablatures alone.
    defp seed_tablature_count(%{"tablatures" => value}),
      do:
        seed_int(
          value,
          1..Entitlements.limit(Entitlements.for_tier(:pro), :tablatures_per_exercise)
        )

    defp seed_tablature_count(_params), do: {:ok, nil}

    @doc """
    `POST /__test__/seed/history`: logs one completed practice session in each of the last
    `weeks` weeks (the current week included) for the signed-in user. Params: `weeks`.
    """
    def seed_free_history(conn, params) do
      with {:ok, weeks} <- seed_int(params["weeks"], 1..520),
           %{user: %User{id: user_id}} <- conn.assigns[:current_scope] do
        now = DateTime.utc_now()
        today = Date.utc_today()

        rows =
          for n <- 0..(weeks - 1) do
            date = Date.add(today, -7 * n)

            %{
              id: Ecto.UUID.generate(),
              user_id: user_id,
              plan_id: nil,
              date: date,
              weekday: Date.day_of_week(date),
              minutes: 10,
              block_count: 1,
              inserted_at: now
            }
          end

        Repo.insert_all(Fretmonk.Practice.CompletedSession, rows)
        send_resp(conn, :no_content, "")
      else
        _ -> send_resp(conn, :bad_request, "")
      end
    end

    # A JSON body carries integers, a form body strings.
    defp seed_int(value, %Range{} = range) when is_integer(value),
      do: if(value in range, do: {:ok, value}, else: :error)

    defp seed_int(value, %Range{} = range) when is_binary(value) do
      case Integer.parse(value) do
        {int, ""} -> seed_int(int, range)
        _ -> :error
      end
    end

    defp seed_int(_value, _range), do: :error

    defp insert_seed_plan(%{user: user}, params) do
      name =
        case params["name"] do
          name when is_binary(name) and name != "" -> name
          _ -> "Plan #{System.unique_integer([:positive])}"
        end

      Repo.insert!(Plans.Plan.create_changeset(user.id, name, seed_active?(user, params)))
    end

    # Seeding an active plan leaves the other active plans alone (up to the account's active-plan limit).
    defp seed_active?(user, params) do
      case params["active"] do
        value when value in [true, "true"] -> true
        value when value in [false, "false"] -> false
        _ -> not Repo.exists?(from(p in Plans.Plan, where: p.user_id == ^user.id and p.active))
      end
    end

    defp seed_active_limit(%{user: user}, params) do
      if seed_active?(user, params) and
           Repo.aggregate(
             from(p in Plans.Plan, where: p.user_id == ^user.id and p.active),
             :count
           ) >=
             Entitlements.limit(user, :active_plans),
         do: {:limit, :active_plans},
         else: :ok
    end

    # Form-encoded `blocks[0][day]` arrives as a map keyed by index.
    defp seed_group_list(groups) when is_map(groups) do
      groups
      |> Enum.sort_by(fn {index, _} -> index |> Integer.parse() |> elem(0) end)
      |> Enum.map(&elem(&1, 1))
    end

    defp seed_group_list(groups), do: groups

    defp parse_seed_groups(groups) do
      Enum.reduce_while(groups, {:ok, []}, fn group, {:ok, acc} ->
        with %{"day" => day, "count" => count} <- group,
             {day, ""} when day in 1..7 <- Integer.parse(to_string(day)),
             {count, ""} when count in 1..30 <- Integer.parse(to_string(count)),
             {minutes, ""} when minutes in 5..120//5 <-
               Integer.parse(to_string(Map.get(group, "duration_minutes", 15))) do
          {:cont, {:ok, [{day, count, minutes, seed_extras(group)} | acc]}}
        else
          _ -> {:halt, :error}
        end
      end)
      |> case do
        {:ok, specs} -> {:ok, Enum.reverse(specs)}
        :error -> :error
      end
    end

    defp insert_seed_clips(_exercise, [], _now), do: :ok

    defp insert_seed_clips(exercise, clips, now) do
      rows =
        clips
        |> Enum.with_index()
        |> Enum.map(fn {clip, position} ->
          %{
            id: Ecto.UUID.generate(),
            exercise_id: exercise.id,
            position: position,
            video_id: clip.video_id,
            start_seconds: clip.start_seconds,
            end_seconds: clip.end_seconds,
            name: clip.name,
            loop: clip.loop,
            inserted_at: now,
            updated_at: now
          }
        end)

      Repo.insert_all(VideoClip, rows)
    end

    defp insert_seed_audio(_exercise, [], _now), do: :ok

    defp insert_seed_audio(exercise, items, now) do
      rows =
        items
        |> Enum.with_index()
        |> Enum.map(fn {item, position} ->
          Map.merge(item, %{
            id: Ecto.UUID.generate(),
            exercise_id: exercise.id,
            position: position,
            inserted_at: now,
            updated_at: now
          })
        end)

      Repo.insert_all(AudioItem, rows)
    end

    # `audio[0][url]`, … arrive as a map keyed by index; `start`/`end` are seconds (absent: nil).
    defp seed_audio(group) do
      group
      |> Map.get("audio", [])
      |> case do
        items when is_map(items) ->
          items
          |> Enum.sort_by(fn {i, _} -> i |> Integer.parse() |> elem(0) end)
          |> Enum.map(&elem(&1, 1))

        items when is_list(items) ->
          items
      end
      |> Enum.filter(&(is_map(&1) and is_binary(&1["url"])))
      |> Enum.map(fn item ->
        %{
          url: item["url"],
          start_seconds: seed_seconds(item["start"]),
          end_seconds: seed_seconds(item["end"]),
          name: if(item["name"] in [nil, ""], do: nil, else: to_string(item["name"])),
          kind: if(item["kind"] == "reference", do: :reference, else: :backing),
          loop: Map.get(item, "loop") in [true, "true"]
        }
      end)
    end

    defp seed_seconds(value) when value in [nil, ""], do: nil
    defp seed_seconds(value), do: value |> to_string() |> String.to_integer()

    # `clips[0][video_id]`, … arrive as a map keyed by index.
    defp seed_clips(group) do
      group
      |> Map.get("clips", [])
      |> case do
        clips when is_map(clips) ->
          clips
          |> Enum.sort_by(fn {i, _} -> i |> Integer.parse() |> elem(0) end)
          |> Enum.map(&elem(&1, 1))

        clips when is_list(clips) ->
          clips
      end
      |> Enum.filter(
        &(is_map(&1) and is_binary(&1["video_id"]) and &1["video_id"] =~ @video_id_format)
      )
      |> Enum.map(fn clip ->
        %{
          video_id: clip["video_id"],
          # Absent keys keep the old 0–30 defaults; an empty value seeds a clip without it.
          start_seconds: clip |> Map.get("start", "0") |> seed_seconds(),
          end_seconds: clip |> Map.get("end", "30") |> seed_seconds(),
          name: if(clip["name"] in [nil, ""], do: nil, else: to_string(clip["name"])),
          loop: Map.get(clip, "loop") in [true, "true"]
        }
      end)
    end

    # An exercise carrying the group's tablatures (`"tablatures"`: the editor's compact JSON array
    # as a string or a list, or the legacy `"tablature"` single object, plus an optional
    # `"tuning"`); an invalid value leaves the exercise without notes.
    defp seed_tablature(%Exercise{} = exercise, nil, _user_id), do: exercise

    defp seed_tablature(%Exercise{} = exercise, {tuning, raw}, user_id) do
      case Tablature.decode_list(
             raw,
             Entitlements.limit(Entitlements.for_user_id(user_id), :tablatures_per_exercise)
           ) do
        {:ok, tablatures} ->
          %{
            exercise
            | tuning: tuning,
              tablatures: Enum.map(tablatures, &TabVariation.from_decoded/1)
          }

        {:error, _} ->
          exercise
      end
    end

    # The group's `"fretboard"` (the editor's JSON string); invalid or absent leaves it Blank.
    defp seed_fretboard(%Exercise{} = exercise, raw) when is_binary(raw) do
      case Fretboard.decode(raw) do
        {:ok, config} -> %{exercise | fretboard: config}
        :error -> exercise
      end
    end

    defp seed_fretboard(%Exercise{} = exercise, _), do: exercise

    # The group's `"chords"` (a list of maps or the editor's JSON string); invalid or absent leaves none.
    defp seed_chords(%Exercise{} = exercise, raw) when is_binary(raw) or is_list(raw) do
      case Chords.decode(raw) do
        {:ok, chords} -> %{exercise | chords: chords}
        {:error, _} -> exercise
      end
    end

    defp seed_chords(%Exercise{} = exercise, _), do: exercise

    # The group's `"chord_label_mode"`: `intervals`; absent or any other value keeps the default notes.
    defp seed_chord_label_mode(%Exercise{} = exercise, "intervals"),
      do: %{exercise | chord_label_mode: :intervals}

    defp seed_chord_label_mode(%Exercise{} = exercise, _), do: exercise

    defp seed_tablature_param(group) do
      tuning =
        case Map.get(group, "tuning") do
          "drop_d" -> :drop_d
          "half_step_down" -> :half_step_down
          _ -> :standard
        end

      case {Map.get(group, "tablatures"), Map.get(group, "tablature")} do
        {raw, _} when is_binary(raw) or is_list(raw) ->
          {tuning, raw}

        {_, raw} when is_binary(raw) ->
          case Jason.decode(raw) do
            {:ok, %{} = single} ->
              {tuning, [Map.merge(single, %{"label" => nil, "tempo_hint" => nil})]}

            _ ->
              nil
          end

        _ ->
          nil
      end
    end

    defp seed_bpm(group, key, default) do
      case Integer.parse(to_string(Map.get(group, key, default))) do
        {bpm, ""} when bpm in 40..240 -> bpm
        _ -> default
      end
    end

    defp seed_extras(group) do
      tools = group |> Map.get("tools", []) |> List.wrap() |> Enum.filter(&is_binary/1)

      %{
        start_bpm: seed_bpm(group, "start_bpm", 60),
        target_bpm: seed_bpm(group, "target_bpm", 120),
        instructions: group |> Map.get("instructions", "") |> to_string(),
        notes: group |> Map.get("notes", "") |> to_string(),
        clips: seed_clips(group),
        audio: seed_audio(group),
        tablature: seed_tablature_param(group),
        fretboard: Map.get(group, "fretboard"),
        chords: Map.get(group, "chords"),
        chord_label_mode: Map.get(group, "chord_label_mode"),
        # A literal map, not `String.to_existing_atom/1`: on a freshly started server the
        # atoms exist only once the Tool module has been loaded.
        tools:
          for(
            tool <- tools,
            atom = Map.get(@seed_tools, tool),
            atom != nil,
            do: atom
          )
      }
    end

    # 1×1 neutral PNG
    @pixel Base.decode64!(
             "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg=="
           )

    @doc """
    `GET /__test__/youtube/oembed`: fake oEmbed whose answer depends on the video id
    (contracts/http-routes.md).
    """
    def youtube_oembed(conn, params) do
      case video_id_from(params["url"]) do
        "unavail0001" ->
          send_resp(conn, 401, "")

        "missing0001" ->
          send_resp(conn, 404, "")

        "brokenx0001" ->
          send_resp(conn, 500, "")

        "slowvid0001" ->
          Process.sleep(5_000)
          ok_oembed(conn, "slowvid0001")

        nil ->
          send_resp(conn, 400, "")

        id ->
          ok_oembed(conn, id)
      end
    end

    @doc "`GET /__test__/youtube/thumb/:id/mqdefault.jpg`: a 1×1 PNG."
    def youtube_thumb(conn, _params) do
      conn
      |> put_resp_content_type("image/png")
      |> send_resp(200, @pixel)
    end

    @doc "`POST /__test__/reports/channel`: the simulated team endpoint; 503 while failing."
    def report_channel(conn, params) do
      case ReportChannel.record(Map.drop(params, ["_format"])) do
        :ok -> json(conn, %{"ok" => true})
        :error -> send_resp(conn, 503, "")
      end
    end

    @doc "`POST /__test__/reminders/clock`: fixes `Fretmonk.Clock` to `now` (ISO 8601), or restores it."
    def reminders_clock(conn, %{"now" => nil}) do
      FixedClock.set(nil)
      send_resp(conn, :no_content, "")
    end

    def reminders_clock(conn, %{"now" => now}) when is_binary(now) do
      case DateTime.from_iso8601(now) do
        {:ok, datetime, _offset} ->
          FixedClock.set(datetime)
          send_resp(conn, :no_content, "")

        {:error, _} ->
          send_resp(conn, :bad_request, "")
      end
    end

    def reminders_clock(conn, _params), do: send_resp(conn, :bad_request, "")

    @doc """
    `POST /__test__/reminders/dispatch`: runs `Dispatch` and every enqueued or retryable `Deliver`
    job inline; answers with the number of emails handed over meanwhile. A job that returns an
    error stays `retryable`, so the next call is its retry, as Oban's backoff would make it.
    """
    def reminders_dispatch(conn, _params) do
      before = length(FakeMailbox.list())
      :ok = Dispatch.perform(%Oban.Job{})

      jobs =
        Repo.all(
          from(j in Oban.Job,
            where:
              j.worker == ^Oban.Worker.to_string(Deliver) and
                j.state in ["available", "retryable"],
            order_by: j.id
          )
        )

      for job <- jobs do
        job = %{job | attempt: job.attempt + 1}

        case Deliver.perform(job) do
          {:error, _reason} ->
            job
            |> Ecto.Changeset.change(state: "retryable", attempt: job.attempt)
            |> Repo.update!()

          _done ->
            job
            |> Ecto.Changeset.change(state: "completed", attempt: job.attempt)
            |> Repo.update!()
        end
      end

      json(conn, %{"sent" => length(FakeMailbox.list()) - before})
    end

    @doc "`POST /__test__/reminders/mailbox/fail`: every send is a temporary error."
    def reminders_mailbox_fail(conn, _params) do
      FakeMailbox.fail()
      send_resp(conn, :no_content, "")
    end

    @doc "`POST /__test__/reminders/mailbox/recover`: sends succeed again."
    def reminders_mailbox_recover(conn, _params) do
      FakeMailbox.recover()
      send_resp(conn, :no_content, "")
    end

    @doc "`POST /__test__/reminders/mailbox/reject`: sends to `email` are permanently rejected."
    def reminders_mailbox_reject(conn, %{"email" => email}) when is_binary(email) do
      FakeMailbox.reject(email)
      send_resp(conn, :no_content, "")
    end

    def reminders_mailbox_reject(conn, _params), do: send_resp(conn, :bad_request, "")

    @doc """
    `POST /__test__/reminders/report`: applies a sending-service report (`record_type`, `type`,
    `message_id`) the way the webhook does, without the HTTP credentials.
    """
    def reminders_report(
          conn,
          %{"record_type" => record_type, "message_id" => message_id} = params
        ) do
      :ok =
        Fretmonk.Reminders.record_report(%{
          "RecordType" => record_type,
          "Type" => params["type"],
          "MessageID" => message_id
        })

      send_resp(conn, :no_content, "")
    end

    def reminders_report(conn, _params), do: send_resp(conn, :bad_request, "")

    @doc """
    `GET /__test__/reminders/off-link`: the path of the signed-in user's personal turn-off link,
    with the setting saved first when the user has none. `404` without a session.
    """
    def reminders_off_link(conn, _params) do
      case conn.assigns[:current_scope] do
        %{user: %User{}} = scope ->
          settings =
            Fretmonk.Reminders.get_settings(scope) ||
              with {:ok, saved} <- Fretmonk.Reminders.save(scope, %{"enabled" => "true"}, "UTC"),
                   do: saved

          path = URI.parse(Fretmonk.Reminders.unsubscribe_url(settings)).path
          json(conn, %{"path" => path})

        _none ->
          send_resp(conn, :not_found, "")
      end
    end

    @doc """
    `POST /__test__/sign-in/email-account`: creates an email account for `email` (with `name`,
    default "Ana"), so a link can be tried before the account-creation path is used.
    """
    def email_account(conn, %{"email" => email} = params) do
      {:ok, address} = Fretmonk.Accounts.EmailAddress.normalize(email)

      # Idempotent: the address's email method decides, so a second call leaves the first account.
      unless Repo.exists?(
               from m in Fretmonk.Accounts.SignInMethod,
                 where: m.kind == :email and m.identifier == ^address
             ) do
        now = Fretmonk.Clock.utc_now()

        Repo.transaction(fn ->
          user =
            %User{}
            |> User.email_account_changeset(%{address: address, locale: "en-US", now: now})
            |> Ecto.Changeset.change(name: params["name"] || "Ana")
            |> Repo.insert!()

          Repo.insert!(
            %Fretmonk.Accounts.SignInMethod{
              user_id: user.id,
              kind: :email,
              identifier: address,
              email: address,
              inserted_at: now,
              updated_at: now
            },
            on_conflict: :nothing,
            conflict_target: [:kind, :identifier]
          )
        end)
      end

      send_resp(conn, :no_content, "")
    end

    @doc """
    `POST /__test__/sign-in/links/age`: moves `inserted_at` and `expires_at` of every sign-in link
    and `inserted_at` of every request record back by `seconds`, so a link can be aged without
    waiting. With `only: "requests"` the links are left alone and only the limit records move, so a
    spec can pass an hour without expiring the live links of other specs. With `email` only that
    address's link moves (the limit records, which hold no address, stay), so a spec can expire its
    own link while specs running in parallel keep theirs.
    """
    def age_sign_in_links(conn, %{"seconds" => seconds} = params)
        when is_integer(seconds) and seconds >= 0 do
      cond do
        params["only"] == "requests" -> age_requests(seconds)
        is_binary(params["email"]) -> age_links(seconds, params["email"])
        true -> age_links(seconds, nil) && age_requests(seconds)
      end

      send_resp(conn, :no_content, "")
    end

    def age_sign_in_links(conn, _params), do: send_resp(conn, :bad_request, "")

    defp age_links(seconds, email) do
      {where, args} = if email, do: {" WHERE email = $2", [seconds, email]}, else: {"", [seconds]}

      Repo.query!(
        "UPDATE email_sign_in_links SET inserted_at = inserted_at - $1::integer * interval '1 second', " <>
          "expires_at = expires_at - $1::integer * interval '1 second'" <> where,
        args
      )
    end

    defp age_requests(seconds) do
      Repo.query!(
        "UPDATE email_sign_in_requests SET inserted_at = inserted_at - $1::integer * interval '1 second'",
        [seconds]
      )
    end

    @doc "`GET /__test__/reminders/mailbox`: the delivered emails."
    def reminders_mailbox(conn, _params) do
      emails =
        for email <- FakeMailbox.list() do
          %{email | headers: Map.new(email.headers)}
        end

      json(conn, %{"emails" => emails})
    end

    @doc "`DELETE /__test__/reminders/mailbox`: forgets the delivered emails."
    def reminders_mailbox_clear(conn, _params) do
      FakeMailbox.clear()
      send_resp(conn, :no_content, "")
    end

    @doc "`POST /__test__/reports/channel/fail`: the endpoint answers 503."
    def report_channel_fail(conn, _params) do
      ReportChannel.set_failing(true)
      send_resp(conn, :no_content, "")
    end

    @doc "`POST /__test__/reports/channel/recover`: the endpoint answers 200 again."
    def report_channel_recover(conn, _params) do
      ReportChannel.set_failing(false)
      send_resp(conn, :no_content, "")
    end

    @doc "`GET /__test__/reports/channel/deliveries`: recorded bodies, optionally by publication."
    def report_channel_deliveries(conn, params),
      do: json(conn, %{"deliveries" => ReportChannel.deliveries(params["publication_id"])})

    @doc "`DELETE /__test__/reports/channel/deliveries`: forgets recorded bodies."
    def report_channel_clear(conn, _params) do
      ReportChannel.clear()
      send_resp(conn, :no_content, "")
    end

    @doc """
    `POST /__test__/reports/age`: moves the `inserted_at` of that user's reports back by
    `seconds` (rate-limit specs).
    """
    def age_reports(conn, %{"email" => email, "seconds" => seconds})
        when is_binary(email) and is_integer(seconds) and seconds > 0 do
      case Repo.get_by(User, email: email) do
        %User{id: user_id} ->
          Repo.update_all(
            from(r in Fretmonk.Reports.Report, where: r.reporter_id == ^user_id),
            set: [
              inserted_at:
                dynamic(
                  [r],
                  fragment(
                    "? - ? * interval '1 second'",
                    r.inserted_at,
                    type(^seconds, :integer)
                  )
                )
            ]
          )

          send_resp(conn, :no_content, "")

        nil ->
          send_resp(conn, :not_found, "")
      end
    end

    def age_reports(conn, _params), do: send_resp(conn, :bad_request, "")

    defp ok_oembed(conn, id),
      do: json(conn, %{"title" => "Test video #{id}"})

    defp video_id_from(url) when is_binary(url) do
      with %URI{query: query} when is_binary(query) <- URI.parse(url),
           %{"v" => id} <- URI.decode_query(query),
           true <- Regex.match?(@video_id_format, id) do
        id
      else
        _ -> nil
      end
    end

    defp video_id_from(_), do: nil
  end
end
