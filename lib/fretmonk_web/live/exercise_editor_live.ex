defmodule FretmonkWeb.ExerciseEditorLive do
  @moduledoc """
  Create and edit one exercise (contracts/ui-screens.md § 2).

  The summary beside the form is written by the `ExerciseEditor` hook, so typing never waits
  for the server. Validation errors appear only after a save attempt.
  """
  use FretmonkWeb, :live_view

  require Logger

  import FretmonkWeb.ExerciseComponents

  alias Fretmonk.Entitlements
  alias Fretmonk.Exercises

  alias Fretmonk.Exercises.{
    AudioInput,
    AudioLink,
    Category,
    ChordLabelMode,
    Chords,
    ClipInput,
    Exercise,
    FaultInjection,
    Fretboard,
    Tablature
  }

  alias Fretmonk.Plans
  alias Fretmonk.YouTube
  alias FretmonkWeb.LimitComponents

  @impl true
  def mount(_params, _session, socket) do
    entitlements = Entitlements.for_scope(socket.assigns.current_scope)

    {:ok,
     assign(socket,
       entitlements: entitlements,
       max_clips: Entitlements.limit(entitlements, :clips_per_exercise),
       max_audio: Entitlements.limit(entitlements, :audio_links_per_exercise),
       locked_tools: LimitComponents.locked_tools_attr(entitlements),
       max_tablatures: Entitlements.limit(entitlements, :tablatures_per_exercise),
       exercise: nil,
       template: nil,
       prefill: nil,
       source_template_id: nil,
       lock_version: nil,
       list_query: %{},
       from: nil,
       attempted?: false,
       saved?: false,
       confirm: nil,
       limit_notice: nil,
       pro_notice: nil,
       read_only?: false,
       exercises_limit: Entitlements.limit(entitlements, :exercises),
       save_state: nil,
       last_params: nil,
       tablature_draft: nil,
       fretboard_draft: :stored,
       chords_draft: :stored,
       label_mode_draft: :stored,
       warnings: [],
       clips: [],
       clip_seq: 0,
       clip_attempted?: false,
       clip_announcement: nil,
       clip_alert: nil,
       audio_items: [],
       audio_seq: 0,
       audio_attempted?: false,
       audio_announcement: nil,
       audio_alert: nil
     )
     |> assign_clip_form(%{})
     |> assign_audio_form(%{})}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    socket = assign(socket, list_query: list_query(params), from: from(socket, params))

    case socket.assigns.live_action do
      :new -> {:noreply, load_new(socket, params["template"])}
      :edit -> {:noreply, load_stored(socket, params["id"])}
    end
  end

  # Only the literal `plan` is recognised, and only when creating (R-14): a fixed token,
  # never a path, so it cannot become an open redirect.
  defp from(%{assigns: %{live_action: :new}}, %{"from" => "plan"}), do: :plan
  defp from(_socket, _params), do: nil

  defp back_path(:plan, _list_query), do: ~p"/plan"
  defp back_path(nil, list_query), do: ~p"/exercises?#{list_query}"

  # `?template=<id>` opens an unsaved copy of a visible template; nothing is stored until
  # Save (FR-011), and an unknown or hidden id is not found.
  defp load_new(socket, template_id) do
    {prefill, exercise, source_template_id, material} =
      new_draft(socket.assigns.current_scope, template_id)

    {clips, audio} = {draft_clips(material), draft_audio(material)}

    socket
    |> assign(page_title: gettext("page_title.exercise_new"))
    |> assign(template: nil, exercise: nil, prefill: prefill, lock_version: nil)
    |> assign(source_template_id: source_template_id)
    |> assign(attempted?: false, saved?: false, warnings: [])
    |> assign(
      confirm: nil,
      save_state: nil,
      last_params: nil,
      tablature_draft: nil,
      fretboard_draft: :stored,
      chords_draft: :stored,
      label_mode_draft: :stored
    )
    |> assign_clips(clips)
    |> assign_audio(audio)
    |> assign_form(Exercises.change_exercise(socket.assigns.current_scope, exercise))
  end

  defp new_draft(_scope, nil),
    do: {nil, struct(Exercise, Exercises.new_exercise_defaults()), nil, nil}

  defp new_draft(scope, id) do
    case Exercises.get_visible_template_with_material(scope, id) do
      %Exercise{} = template ->
        prefill = struct(Exercise, template_values(template))
        {prefill, prefill, template.id, template}

      nil ->
        raise Ecto.NoResultsError, queryable: Exercise
    end
  end

  defp template_values(template) do
    Map.take(template, [
      :name,
      :category,
      :default_duration_minutes,
      :default_start_bpm,
      :default_target_bpm,
      :instructions,
      :tuning,
      :tablatures,
      :fretboard,
      :chords,
      :chord_label_mode
    ])
  end

  # After the first save the editor patches to the stored exercise; it already holds it.
  defp load_stored(%{assigns: %{exercise: %Exercise{id: id}}} = socket, id),
    do: assign(socket, :page_title, gettext("page_title.exercise_edit"))

  defp load_stored(socket, id) do
    case Exercises.get_library_item(socket.assigns.current_scope, id) do
      nil ->
        raise Ecto.NoResultsError, queryable: Exercise

      {:template, template} ->
        assign(socket,
          page_title: gettext("page_title.template"),
          template: template,
          material: Exercises.material_payloads(template),
          prefill: nil,
          exercise: nil,
          confirm: nil
        )

      {:own, exercise} ->
        socket
        |> assign(template: nil, prefill: nil)
        |> assign(page_title: gettext("page_title.exercise_edit"))
        |> assign(exercise: exercise, lock_version: exercise.lock_version)
        |> assign(read_only?: Exercises.read_only?(socket.assigns.current_scope, exercise))
        |> assign(attempted?: false, saved?: false, warnings: [])
        |> assign(
          confirm: nil,
          save_state: nil,
          last_params: nil,
          tablature_draft: nil,
          fretboard_draft: :stored,
          chords_draft: :stored,
          label_mode_draft: :stored
        )
        |> assign_clips(draft_clips(exercise))
        |> assign_audio(draft_audio(exercise))
        |> assign_form(Exercises.change_exercise(socket.assigns.current_scope, exercise))
    end
  end

  # Templates are read-only: every event is refused here, whatever its name or payload.
  @impl true
  def handle_event(_event, _params, %{assigns: %{template: %Exercise{}}} = socket),
    do: {:noreply, put_flash(socket, :info, gettext("exercise.template.read_only"))}

  def handle_event("validate", %{"exercise" => params}, socket) do
    changeset =
      Exercises.change_exercise(
        socket.assigns.current_scope,
        base(socket),
        without_hook_fields(params)
      )

    {:noreply,
     socket
     |> assign(saved?: false, warnings: [], last_params: params)
     |> update(:clips, &sync_loops(&1, params["clips"]))
     |> update(:audio_items, &sync_loops(&1, params["audio_items"]))
     |> assign_form(changeset, socket.assigns.attempted?)}
  end

  # The recovered form is the draft: fields and clips come from its params, and the lookups
  # (not part of the form) start again.
  def handle_event("recover", params, socket) do
    params = Map.get(params, "exercise", %{})

    changeset =
      Exercises.change_exercise(
        socket.assigns.current_scope,
        base(socket),
        without_hook_fields(params)
      )

    clips = recovered_clips(params)

    {:noreply,
     socket
     |> assign(saved?: false, warnings: [], last_params: params)
     |> assign(
       :tablature_draft,
       recovered_tablatures(base(socket), params)
     )
     |> assign(:fretboard_draft, recovered_fretboard(params))
     |> assign(:chords_draft, recovered_chords(params))
     |> assign(:label_mode_draft, recovered_label_mode(params))
     |> assign_clips(clips)
     |> assign_audio(recovered_audio(params))
     |> assign_form(changeset, socket.assigns.attempted?)}
  end

  def handle_event("save", %{"exercise" => params}, socket),
    do: {:noreply, attempt_save(socket, params, socket.assigns.lock_version)}

  def handle_event("validate_clip", %{"clip" => params}, socket),
    do:
      {:noreply,
       socket
       |> assign(:clip_alert, nil)
       |> assign_clip_form(params, socket.assigns.clip_attempted?)}

  # The clip limit is also enforced here, since the disabled button can be bypassed.
  def handle_event("add_clip", _params, %{assigns: %{clips: clips, max_clips: max}} = socket)
      when is_integer(max) and length(clips) >= max,
      do: {:noreply, socket}

  def handle_event("add_clip", %{"clip" => params}, socket) do
    case params |> ClipInput.changeset() |> ClipInput.apply() do
      {:ok, values} ->
        {:noreply, append_clip(socket, values)}

      {:error, changeset} ->
        {:noreply,
         socket
         |> assign(clip_attempted?: true, clip_announcement: nil)
         |> assign(:clip_alert, clip_alert(changeset))
         |> assign_clip_form(params, true)
         |> push_event("clip:focus_invalid", %{})}
    end
  end

  # Only the flag of a clip already in the list flips; an unknown key is ignored.
  def handle_event("toggle_clip_loop", %{"key" => key}, socket) do
    clips =
      for clip <- socket.assigns.clips,
          do: if(clip.key == key, do: %{clip | loop: not clip.loop}, else: clip)

    {:noreply, assign(socket, :clips, clips)}
  end

  def handle_event("remove_clip", %{"key" => key}, socket) do
    clips = socket.assigns.clips

    case Enum.find_index(clips, &(&1.key == key)) do
      nil ->
        {:noreply, socket}

      index ->
        removed = Enum.at(clips, index)
        remaining = List.delete_at(clips, index)

        {:noreply,
         socket
         |> assign(
           clips: remaining,
           clip_announcement: {:removed, clip_display_name(removed, index)}
         )
         |> push_event("clip:focus", %{id: focus_after_remove(remaining, index)})}
    end
  end

  def handle_event("validate_audio", %{"audio" => params}, socket),
    do:
      {:noreply,
       socket
       |> assign(:audio_alert, nil)
       |> assign_audio_form(params, socket.assigns.audio_attempted?)}

  # The audio-link limit is also enforced here, since the disabled button can be bypassed.
  def handle_event(
        "add_audio",
        %{"audio" => params},
        %{assigns: %{audio_items: items, max_audio: max}} = socket
      )
      when is_integer(max) and length(items) >= max do
    {:noreply,
     socket
     |> assign(audio_announcement: nil)
     |> assign(:audio_alert, translate_error({"audio.error.limit", count: max}))
     |> assign_audio_form(params, socket.assigns.audio_attempted?)}
  end

  def handle_event("add_audio", %{"audio" => params}, socket) do
    case params |> AudioInput.changeset() |> AudioInput.apply() do
      {:ok, values} ->
        {:noreply, append_audio(socket, values)}

      {:error, changeset} ->
        {:noreply,
         socket
         |> assign(audio_attempted?: true, audio_announcement: nil)
         |> assign(:audio_alert, clip_alert(changeset))
         |> assign_audio_form(params, true)
         |> push_event("audio:focus_invalid", %{})}
    end
  end

  # Only the flag of an item already in the list flips; an unknown key is ignored.
  def handle_event("toggle_audio_loop", %{"key" => key}, socket) do
    items =
      for item <- socket.assigns.audio_items,
          do: if(item.key == key, do: %{item | loop: not item.loop}, else: item)

    {:noreply, assign(socket, :audio_items, items)}
  end

  # Only the type of an item already in the list flips; an unknown key is ignored.
  def handle_event("toggle_audio_kind", %{"key" => key}, socket) do
    items = socket.assigns.audio_items

    case Enum.find(items, &(&1.key == key)) do
      nil ->
        {:noreply, socket}

      %{kind: kind} ->
        flipped = if kind == :backing, do: :reference, else: :backing

        {:noreply,
         assign(socket,
           audio_items:
             for(item <- items, do: if(item.key == key, do: %{item | kind: flipped}, else: item)),
           audio_announcement: {:kind, flipped}
         )}
    end
  end

  def handle_event("remove_audio", %{"key" => key}, socket) do
    items = socket.assigns.audio_items

    case Enum.find_index(items, &(&1.key == key)) do
      nil ->
        {:noreply, socket}

      index ->
        removed = Enum.at(items, index)
        remaining = List.delete_at(items, index)

        {:noreply,
         socket
         |> assign(audio_items: remaining)
         |> assign(audio_announcement: {:removed, audio_display_name(removed)})
         |> push_event("audio:focus", %{id: audio_focus_after_remove(remaining, index)})}
    end
  end

  def handle_event("reload", _params, %{assigns: %{exercise: %Exercise{} = exercise}} = socket) do
    case Exercises.get_exercise(socket.assigns.current_scope, exercise.id) do
      nil ->
        {:noreply, assign(socket, confirm: :deleted_elsewhere, save_state: nil)}

      latest ->
        {:noreply,
         socket
         |> assign(exercise: latest, lock_version: latest.lock_version)
         |> assign(attempted?: false, saved?: false, warnings: [])
         |> assign(
           confirm: nil,
           save_state: nil,
           last_params: nil,
           tablature_draft: nil,
           fretboard_draft: :stored,
           chords_draft: :stored,
           label_mode_draft: :stored
         )
         |> assign_clips(draft_clips(latest))
         |> assign_audio(draft_audio(latest))
         |> assign_form(Exercises.change_exercise(socket.assigns.current_scope, latest))
         |> push_event("tablature:stored", Tablature.to_payload(latest))
         |> push_event("fretboard:stored", fretboard_event(latest))
         |> push_event("chords:stored", chords_event(latest))}
    end
  end

  def handle_event("overwrite", _params, %{assigns: %{exercise: %Exercise{} = exercise}} = socket) do
    case Exercises.get_exercise(socket.assigns.current_scope, exercise.id) do
      nil -> {:noreply, assign(socket, confirm: :deleted_elsewhere, save_state: nil)}
      latest -> {:noreply, attempt_save(socket, socket.assigns.last_params, latest.lock_version)}
    end
  end

  def handle_event("save_as_new", _params, %{assigns: %{last_params: params}} = socket)
      when is_map(params) do
    socket = assign(socket, exercise: nil, lock_version: nil, confirm: nil)
    {:noreply, attempt_save(socket, params, nil)}
  end

  def handle_event(event, _params, socket) when event in ~w(reload overwrite save_as_new),
    do: {:noreply, socket}

  # The count is read when the delete button is armed, so it reflects the plan as it is now.
  def handle_event("delete_impact", _params, %{assigns: %{exercise: %Exercise{id: id}}} = socket) do
    count = Plans.count_blocks_using_exercise(socket.assigns.current_scope, id)

    impact =
      if count > 0,
        do: ngettext("plan.used_in_blocks.one", "plan.used_in_blocks.other", count),
        else: nil

    {:reply, %{impact: impact}, socket}
  end

  def handle_event(
        "delete_exercise",
        _params,
        %{assigns: %{exercise: %Exercise{} = exercise}} = socket
      ) do
    FaultInjection.maybe_fail!(:exercise_delete, socket.assigns.current_scope.user.id)

    flash =
      case Exercises.delete_exercise(socket.assigns.current_scope, exercise.id) do
        :ok -> gettext("exercise.deleted")
        {:error, :not_found} -> gettext("exercise.already_deleted")
        {:error, :template} -> gettext("exercise.template.read_only")
      end

    {:reply, %{status: "deleted"},
     socket
     |> put_flash(:info, flash)
     |> push_navigate(to: ~p"/exercises?#{socket.assigns.list_query}")}
  rescue
    error in [DBConnection.ConnectionError, Postgrex.Error] ->
      Logger.error("exercise delete failed",
        event: "exercise.delete_failed",
        exception: inspect(error.__struct__),
        correlation_id: socket.assigns[:correlation_id]
      )

      {:reply, %{status: "failed", message: gettext("exercises.delete_failed")}, socket}
  end

  # A draft that was never stored has nothing to delete or count.
  def handle_event("delete_impact", _params, socket), do: {:reply, %{impact: nil}, socket}
  def handle_event("delete_exercise", _params, socket), do: {:reply, %{status: "refused"}, socket}

  @impl true
  def handle_async({:lookup, video_id}, result, socket) do
    info =
      case result do
        {:ok, info} -> info
        {:exit, _reason} -> :unknown
      end

    {:noreply, assign(socket, :clips, apply_lookup(socket.assigns.clips, video_id, info))}
  end

  defp stored_tablature_count(nil), do: 0
  defp stored_tablature_count(exercise), do: length(exercise.tablatures || [])

  # A missing `clips` key would leave the stored list untouched; an empty form means none.
  defp attempt_save(socket, params, version) do
    params = params |> Map.put_new("clips", %{}) |> Map.put_new("audio_items", %{})

    socket =
      assign(socket, last_params: params, save_state: nil, limit_notice: nil, pro_notice: nil)

    case persist(socket, params, version) do
      {:ok, exercise, warnings} ->
        socket
        |> assign(
          confirm: nil,
          tablature_draft: nil,
          fretboard_draft: :stored,
          chords_draft: :stored,
          label_mode_draft: :stored
        )
        |> saved(exercise, warnings)
        |> push_event("tablature:stored", Tablature.to_payload(exercise))
        |> push_event("fretboard:stored", fretboard_event(exercise))
        |> push_event("chords:stored", chords_event(exercise))
        |> save_result("saved")

      {:error, %Ecto.Changeset{} = changeset} ->
        socket
        |> assign(attempted?: true, saved?: false, warnings: [], confirm: nil)
        |> assign(:audio_alert, audio_save_alert(changeset))
        |> assign(:pro_notice, pro_part(changeset))
        |> assign_form(changeset, true)
        |> save_result("invalid")
        |> push_event_focus_refusal(changeset)

      {:error, :stale, _latest} ->
        socket
        |> assign(confirm: :stale, saved?: false, warnings: [])
        |> assign_form(
          Exercises.change_exercise(socket.assigns.current_scope, base(socket), params)
        )
        |> save_result("stale")
        |> push_event("exercise:open_dialog", %{id: "stale-exercise-dialog"})

      {:error, :not_found} ->
        socket
        |> assign(confirm: :deleted_elsewhere, saved?: false, warnings: [])
        |> assign_form(
          Exercises.change_exercise(socket.assigns.current_scope, base(socket), params)
        )
        |> save_result("deleted_elsewhere")

      {:error, :template} ->
        socket
        |> put_flash(:info, gettext("exercise.template.read_only"))
        |> save_result("invalid")

      # Refused at the limit: nothing was stored and the typed form stays as it is (FR-006).
      {:limit, :exercises, %{limit: limit, count: count}} ->
        socket
        |> assign(saved?: false, warnings: [], confirm: nil)
        |> assign(limit_notice: %{limit: limit, count: count})
        |> assign_form(
          Exercises.change_exercise(socket.assigns.current_scope, base(socket), params)
        )
        |> save_result("refused")
        |> push_event("exercise:focus_notice", %{id: "exercise-limit-notice"})

      # The exercise went read-only after the screen opened: nothing was stored (FR-010).
      {:read_only, :exercise, _limit} ->
        socket
        |> assign(saved?: false, warnings: [], confirm: nil, read_only?: true)
        |> assign_form(
          Exercises.change_exercise(socket.assigns.current_scope, base(socket), params)
        )
        |> save_result("refused")
        |> push_event("exercise:focus_notice", %{id: "exercise-read-only-notice"})

      :failed ->
        socket
        |> assign(saved?: false, warnings: [])
        |> assign_form(
          Exercises.change_exercise(socket.assigns.current_scope, base(socket), params)
        )
        |> save_result("failed")
    end
  end

  # The Pro part a refused save names (feature 069, FR-010): one notice for the whole refusal, the
  # first part in the order audio, region, CAGED, drawing.
  @pro_errors [
    {:audio_items, "pro.error.audio_changed", :audio},
    {:fretboard, "pro.error.region_changed", :region},
    {:fretboard, "pro.error.caged_changed", :caged},
    {:fretboard, "pro.error.drawing_changed", :drawing}
  ]

  defp pro_part(%Ecto.Changeset{errors: errors}) do
    Enum.find_value(@pro_errors, fn {field, message, part} ->
      if Enum.any?(errors, &match?({^field, {^message, _}}, &1)), do: part
    end)
  end

  # The notice takes focus; otherwise the first invalid field does.
  defp push_event_focus_refusal(socket, changeset) do
    case pro_part(changeset) do
      nil -> push_event(socket, "exercise:focus_invalid", %{})
      _part -> push_event(socket, "exercise:focus_notice", %{id: "pro-notice"})
    end
  end

  # Tells the form's save indicator how the attempt ended (contracts/live-events.md § 2).
  defp save_result(socket, status),
    do: push_event(socket, "exercise:save_result", %{status: status})

  # Writes are single statements, so a failure stores nothing partial (R-06). Only the
  # exception module is logged; its message and the params can echo exercise content.
  defp persist(socket, params, version) do
    scope = socket.assigns.current_scope

    try do
      case socket.assigns.exercise do
        nil ->
          Exercises.create_exercise(scope, params, template_id: socket.assigns.source_template_id)

        exercise ->
          Exercises.update_exercise(scope, exercise.id, version, params)
      end
    rescue
      exception ->
        Logger.error("exercise save failed",
          event: "exercise.save_failed",
          exception: inspect(exception.__struct__),
          correlation_id: socket.assigns[:correlation_id],
          user_id: scope.user.id
        )

        :failed
    end
  end

  defp saved(socket, exercise, warnings) do
    created? = is_nil(socket.assigns.exercise)

    socket =
      socket
      |> assign(exercise: exercise, lock_version: exercise.lock_version)
      |> assign(attempted?: false, saved?: true, warnings: warnings)
      |> assign(:clips, stored_clips(socket.assigns.clips, exercise))
      |> assign(:audio_items, stored_audio(socket.assigns.audio_items, exercise))
      |> assign_form(Exercises.change_exercise(socket.assigns.current_scope, exercise))
      |> push_event("kept-week-stale", %{})

    cond do
      created? and socket.assigns.from == :plan ->
        push_navigate(socket, to: ~p"/plan")

      created? ->
        push_patch(socket,
          to: ~p"/exercises/#{exercise.id}?#{socket.assigns.list_query}",
          replace: true
        )

      true ->
        socket
    end
  end

  # Clips, tablature and tuning are written by their own hooks: typing in another field never
  # validates them, and the clips have their own list (editor-form.md § 4).
  defp without_hook_fields(params),
    do: Map.drop(params, ["clips", "audio_items", "tablatures", "tuning", "fretboard", "chords"])

  # The draft of the tablature section from a recovered form: decoded with the same rules as
  # `Tablature.decode_list/2`, keeping the stored value when it is not valid (editor-form.md § 3).
  # The count is not cut here: a recovered list that grows past what is stored is refused on save
  # by the growth-only rule (068, R-04), and a list kept above the limit is recovered whole.
  defp recovered_tablatures(base, params) do
    tuning = recovered_tuning(params["tuning"], base.tuning)

    case Tablature.decode_list(params["tablatures"], :unlimited) do
      {:ok, tablatures} ->
        Tablature.to_payload(%{tuning: tuning, tablatures: tablatures})

      {:error, _} ->
        if tuning == base.tuning, do: nil, else: Tablature.to_payload(%{base | tuning: tuning})
    end
  end

  # A valid recovered diagram becomes the hook's initial value; anything else keeps the stored
  # one (editor-form.md § 2). `:stored` means "use the exercise's own".
  defp recovered_fretboard(params) do
    case Fretboard.decode(params["fretboard"]) do
      {:ok, nil} -> nil
      {:ok, config} -> Fretboard.normalize(config)
      :error -> :stored
    end
  end

  # A valid recovered list becomes the hook's initial value; anything else keeps the stored one.
  defp recovered_chords(%{"chords" => value}) when is_binary(value) do
    case Chords.decode(value) do
      {:ok, chords} -> Chords.normalize(chords)
      {:error, _reason} -> :stored
    end
  end

  defp recovered_chords(_params), do: :stored

  # The recovered mode is the draft's; anything else keeps the stored one.
  defp recovered_label_mode(%{"chord_label_mode" => mode}) when mode in ["notes", "intervals"],
    do: mode

  defp recovered_label_mode(_params), do: :stored

  defp chords_event(%Exercise{chords: chords, chord_label_mode: mode}),
    do: %{value: Jason.encode!(chords), label_mode: ChordLabelMode.read(mode)}

  defp fretboard_event(%Exercise{fretboard: fretboard}),
    do: %{value: serialize_fretboard(fretboard)}

  defp serialize_fretboard(nil), do: "blank"
  defp serialize_fretboard(config), do: Jason.encode!(config)

  defp recovered_tuning(value, fallback) do
    Enum.find([:standard, :drop_d, :half_step_down], fallback, &(Atom.to_string(&1) == value))
  end

  # The messages of a failed add, once each, for the live region (R-12).
  defp clip_alert(changeset) do
    changeset.errors
    |> Enum.map(fn {_field, error} -> translate_error(error) end)
    |> Enum.uniq()
    |> Enum.join(" ")
  end

  # The audio errors of a refused Save: the list's own error plus those of each stored item.
  defp audio_save_alert(changeset) do
    nested =
      case Ecto.Changeset.get_change(changeset, :audio_items) do
        items when is_list(items) -> Enum.flat_map(items, & &1.errors)
        _ -> []
      end

    errors =
      Keyword.get_values(changeset.errors, :audio_items) ++ Keyword.values(nested)

    case Enum.reject(errors, fn {message, _opts} ->
           message == "is invalid" or String.starts_with?(message, "pro.error.")
         end) do
      [] -> nil
      errors -> errors |> Enum.map(&translate_error/1) |> Enum.uniq() |> Enum.join(" ")
    end
  end

  # The next row's Remove button, else the previous one, else the link field.
  defp focus_after_remove(remaining, index) do
    case Enum.at(remaining, index) || List.last(remaining) do
      nil -> "clip_url"
      clip -> "clip-remove-#{clip.key}"
    end
  end

  # Only the flag of clips or audio items already in the list changes; keys unknown to the
  # draft are ignored.
  defp sync_loops(media, submitted) when is_map(submitted) do
    loops =
      for {_index, %{"key" => key} = row} <- submitted,
          into: %{},
          do: {key, row["loop"] == "true"}

    for item <- media, do: %{item | loop: Map.get(loops, item.key, item.loop)}
  end

  defp sync_loops(media, _submitted), do: media

  defp append_clip(socket, values) do
    clips = socket.assigns.clips

    clip = %{
      key: new_key(),
      video_id: values.video_id,
      start_seconds: values.start_seconds,
      end_seconds: values.end_seconds,
      name: values.name,
      loop: false,
      status: :pending,
      title: nil
    }

    {clip, lookup?} = inherit_lookup(clip, clips)

    socket
    |> assign(
      clips: clips ++ [clip],
      clip_attempted?: false,
      clip_announcement: :added,
      clip_alert: nil
    )
    |> update(:clip_seq, &(&1 + 1))
    |> then(&assign_clip_form(&1, %{}))
    |> start_lookups(if lookup?, do: [clip.video_id], else: [])
    |> push_event("clip:focus", %{id: "clip_url"})
  end

  # A video already in the list shares its lookup result (or its pending lookup).
  defp inherit_lookup(clip, clips) do
    case Enum.find(clips, &(&1.video_id == clip.video_id)) do
      nil -> {clip, true}
      sibling -> {%{clip | status: sibling.status, title: sibling.title}, false}
    end
  end

  # Rows with a missing or malformed value are dropped; a missing `clips` means none.
  defp recovered_clips(%{"clips" => rows}) when is_map(rows) do
    rows
    |> Enum.flat_map(fn {index, row} ->
      with {position, ""} <- Integer.parse(to_string(index)),
           {:ok, clip} <- recovered_clip(row) do
        [{position, clip}]
      else
        _ -> []
      end
    end)
    |> Enum.sort_by(&elem(&1, 0))
    |> Enum.map(&elem(&1, 1))
    |> Enum.uniq_by(& &1.key)
  end

  defp recovered_clips(_params), do: []

  defp recovered_clip(%{"key" => key, "video_id" => video_id} = row)
       when is_binary(key) and is_binary(video_id) do
    with true <- String.match?(video_id, ~r/\A[A-Za-z0-9_-]{11}\z/),
         {:ok, start} <- recovered_seconds(row["start_seconds"]),
         {:ok, stop} <- recovered_seconds(row["end_seconds"]),
         true <- is_nil(stop) or stop > (start || 0) do
      {:ok,
       %{
         key: key,
         video_id: video_id,
         start_seconds: start,
         end_seconds: stop,
         name: recovered_name(row["name"]),
         loop: row["loop"] == "true",
         status: :pending,
         title: nil
       }}
    else
      _ -> :error
    end
  end

  defp recovered_clip(_row), do: :error

  defp draft_clips(%Exercise{clips: clips}) when is_list(clips) do
    for clip <- clips do
      %{
        key: new_key(),
        video_id: clip.video_id,
        start_seconds: clip.start_seconds,
        end_seconds: clip.end_seconds,
        name: clip.name,
        loop: clip.loop,
        status: :pending,
        title: nil
      }
    end
  end

  defp draft_clips(_), do: []

  # After a save the draft keeps its keys and lookup results; only the values come from storage.
  defp stored_clips(draft, %Exercise{clips: stored}) when length(draft) == length(stored) do
    for {clip, row} <- Enum.zip(draft, stored) do
      %{
        clip
        | video_id: row.video_id,
          start_seconds: row.start_seconds,
          end_seconds: row.end_seconds,
          loop: row.loop,
          name: row.name
      }
    end
  end

  defp stored_clips(_draft, exercise), do: draft_clips(exercise)

  defp assign_clips(socket, clips) do
    socket
    |> assign(clips: clips, clip_attempted?: false, clip_announcement: nil, clip_alert: nil)
    |> assign_clip_form(%{})
    |> start_lookups(clips |> Enum.map(& &1.video_id) |> Enum.uniq())
  end

  defp start_lookups(socket, video_ids) do
    if connected?(socket) do
      Enum.reduce(video_ids, socket, fn video_id, acc ->
        start_async(acc, {:lookup, video_id}, fn -> YouTube.video_info(video_id) end)
      end)
    else
      socket
    end
  end

  defp apply_lookup(clips, video_id, info) do
    for clip <- clips do
      cond do
        clip.video_id != video_id -> clip
        match?({:available, _}, info) -> %{clip | status: :available, title: elem(info, 1).title}
        true -> %{clip | status: info, title: nil}
      end
    end
  end

  defp assign_clip_form(socket, params, show_errors? \\ false) do
    changeset = ClipInput.changeset(params)
    changeset = if show_errors?, do: %{changeset | action: :validate}, else: changeset
    form = to_form(changeset, as: :clip, id: "clip-#{socket.assigns.clip_seq}")
    assign(socket, :clip_form, form)
  end

  defp new_key, do: "c-" <> Ecto.UUID.generate()

  defp append_audio(socket, values) do
    item = Map.merge(values, %{key: "a-" <> Ecto.UUID.generate(), kind: :backing, loop: false})

    socket
    |> assign(
      audio_items: socket.assigns.audio_items ++ [item],
      audio_attempted?: false,
      audio_announcement: :added,
      audio_alert: nil
    )
    |> update(:audio_seq, &(&1 + 1))
    |> then(&assign_audio_form(&1, %{}))
    |> push_event("audio:focus", %{id: "audio_url"})
  end

  # The next row's Remove button, else the previous one, else the link field.
  defp audio_focus_after_remove(remaining, index) do
    case Enum.at(remaining, index) || List.last(remaining) do
      nil -> "audio_url"
      item -> "audio-remove-#{item.key}"
    end
  end

  defp draft_audio(%Exercise{audio_items: items}) when is_list(items) do
    for item <- items do
      %{
        key: "a-" <> Ecto.UUID.generate(),
        url: item.url,
        start_seconds: item.start_seconds,
        end_seconds: item.end_seconds,
        name: item.name,
        kind: item.kind,
        loop: item.loop
      }
    end
  end

  defp draft_audio(_), do: []

  # After a save the draft keeps its keys; only the values come from storage.
  defp stored_audio(draft, %Exercise{audio_items: stored}) when length(draft) == length(stored) do
    for {item, row} <- Enum.zip(draft, stored) do
      %{
        item
        | url: row.url,
          start_seconds: row.start_seconds,
          end_seconds: row.end_seconds,
          name: row.name,
          kind: row.kind,
          loop: row.loop
      }
    end
  end

  defp stored_audio(_draft, exercise), do: draft_audio(exercise)

  # Rows with a missing or malformed value are dropped; a missing `audio_items` means none.
  defp recovered_audio(%{"audio_items" => rows}) when is_map(rows) do
    rows
    |> Enum.flat_map(fn {index, row} ->
      with {position, ""} <- Integer.parse(to_string(index)),
           {:ok, item} <- recovered_audio_item(row) do
        [{position, item}]
      else
        _ -> []
      end
    end)
    |> Enum.sort_by(&elem(&1, 0))
    |> Enum.map(&elem(&1, 1))
    |> Enum.uniq_by(& &1.key)
  end

  defp recovered_audio(_params), do: []

  defp recovered_audio_item(%{"key" => key, "url" => url} = row)
       when is_binary(key) and is_binary(url) do
    with {:ok, url} <- AudioLink.validate(url),
         {:ok, start} <- recovered_seconds(row["start_seconds"]),
         {:ok, stop} <- recovered_seconds(row["end_seconds"]),
         true <- is_nil(stop) or stop > (start || 0),
         {:ok, kind} <- recovered_kind(row["kind"]) do
      {:ok,
       %{
         key: key,
         url: url,
         start_seconds: start,
         end_seconds: stop,
         name: recovered_name(row["name"]),
         kind: kind,
         loop: row["loop"] == "true"
       }}
    else
      _ -> :error
    end
  end

  defp recovered_audio_item(_row), do: :error

  defp recovered_seconds(value) when value in [nil, ""], do: {:ok, nil}

  defp recovered_seconds(value) do
    case Integer.parse(to_string(value)) do
      {seconds, ""} when seconds >= 0 and seconds <= 43_200 -> {:ok, seconds}
      _ -> :error
    end
  end

  defp recovered_kind("reference"), do: {:ok, :reference}
  defp recovered_kind(_kind), do: {:ok, :backing}

  defp recovered_name(name) when is_binary(name) do
    case name |> String.trim() |> String.slice(0, 100) do
      "" -> nil
      name -> name
    end
  end

  defp recovered_name(_name), do: nil

  defp assign_audio(socket, items) do
    socket
    |> assign(
      audio_items: items,
      audio_attempted?: false,
      audio_announcement: nil,
      audio_alert: nil
    )
    |> assign_audio_form(%{})
  end

  defp assign_audio_form(socket, params, show_errors? \\ false) do
    changeset = AudioInput.changeset(params)
    changeset = if show_errors?, do: %{changeset | action: :validate}, else: changeset
    form = to_form(changeset, as: :audio, id: "audio-#{socket.assigns.audio_seq}")
    assign(socket, :audio_form, form)
  end

  defp fretboard_initial(:stored, exercise), do: exercise.fretboard
  defp fretboard_initial(draft, _exercise), do: draft

  defp chords_initial(:stored, exercise), do: exercise.chords || []
  defp chords_initial(draft, _exercise), do: draft

  defp label_mode_initial(:stored, exercise), do: ChordLabelMode.read(exercise.chord_label_mode)
  defp label_mode_initial(draft, _exercise), do: draft

  defp base(%{assigns: %{exercise: nil, prefill: %Exercise{} = prefill}}), do: prefill

  defp base(%{assigns: %{exercise: nil}}),
    do: struct(Exercise, Exercises.new_exercise_defaults())

  defp base(%{assigns: %{exercise: exercise}}), do: exercise

  defp draft_has_notes?(%{tablatures: tablatures}), do: Enum.any?(tablatures, &(&1.notes != []))
  defp draft_has_notes?(_), do: false

  defp base_defaults, do: struct(Exercise, Exercises.new_exercise_defaults())

  # The last stored values (or the new-exercise defaults), compared by the hook to find
  # unsaved changes. Rebuilt on every render, so each stored change moves the baseline.
  defp baseline_json(exercise) do
    exercise = exercise || struct(Exercise, Exercises.new_exercise_defaults())

    Phoenix.json_library().encode!(%{
      "name" => exercise.name || "",
      "category" => to_string(exercise.category),
      "default_duration_minutes" => to_string(exercise.default_duration_minutes),
      "default_start_bpm" => to_string(exercise.default_start_bpm),
      "default_target_bpm" => to_string(exercise.default_target_bpm),
      "instructions" => exercise.instructions || "",
      "clips" => baseline_clips(exercise),
      "audio_items" => baseline_audio(exercise),
      "tuning" => to_string(exercise.tuning),
      "tablatures" => exercise |> Tablature.to_payload() |> Map.fetch!(:tablatures),
      "fretboard" => serialize_fretboard(exercise.fretboard),
      "chords" => exercise.chords || [],
      "chord_label_mode" => ChordLabelMode.read(exercise.chord_label_mode)
    })
  end

  defp baseline_clips(%Exercise{clips: clips}) when is_list(clips),
    do: Enum.map(clips, &[&1.video_id, &1.start_seconds, &1.end_seconds, &1.name, &1.loop])

  defp baseline_clips(_), do: []

  defp baseline_audio(%Exercise{audio_items: items}) when is_list(items),
    do:
      Enum.map(
        items,
        &[&1.url, &1.start_seconds, &1.end_seconds, &1.name, to_string(&1.kind), &1.loop]
      )

  defp baseline_audio(_), do: []

  defp assign_form(socket, changeset, show_errors? \\ false) do
    changeset = if show_errors?, do: %{changeset | action: :validate}, else: changeset
    assign(socket, :form, to_form(changeset, as: :exercise))
  end

  defp list_query(params) do
    q = params |> Map.get("q", "") |> to_string() |> String.slice(0, 200)
    category = params |> Map.get("category") |> Category.parse()
    origin = Map.get(params, "origin")

    %{}
    |> then(&if(String.trim(q) == "", do: &1, else: Map.put(&1, "q", q)))
    |> then(&if(category, do: Map.put(&1, "category", Atom.to_string(category)), else: &1))
    |> then(&if(origin in ~w(mine templates), do: Map.put(&1, "origin", origin), else: &1))
  end

  @impl true
  def render(%{template: %Exercise{}} = assigns) do
    ~H"""
    <Layouts.frame
      current_scope={@current_scope}
      current_destination={@current_destination}
      flash={@flash}
    >
      <.template_view
        template={@template}
        tablatures={@material.tablatures}
        chords={@material.chords}
        chord_label_mode={@material.chord_label_mode}
        fretboard={@material.fretboard}
        customize_path={~p"/exercises/new?#{Map.put(@list_query, "template", @template.id)}"}
        back_path={~p"/exercises?#{@list_query}"}
      />
    </Layouts.frame>
    """
  end

  def render(assigns) do
    ~H"""
    <Layouts.frame
      current_scope={@current_scope}
      current_destination={@current_destination}
      flash={@flash}
    >
      <.page_header id="exercise-editor-header">
        <:back>
          <.back_link id="back-to-list" navigate={back_path(@from, @list_query)}>
            {gettext("exercise.back_to_list")}
          </.back_link>
        </:back>
        <:title>
          <h1 id="exercise-editor-heading">
            {if @live_action == :new,
              do: gettext("exercise.editor.new_heading"),
              else: gettext("exercise.editor.edit_heading")}
          </h1>
        </:title>
        <:subtitle>
          <p id="exercise-editor-intro">{gettext("exercise.editor.intro")}</p>
          <p
            :if={@exercise && Exercise.provenance(@exercise) in [:team_copy, :community_copy]}
            id="exercise-origin"
          >
            <.origin_note exercise={@exercise} />
          </p>
        </:subtitle>
        <:aside>
          <.link
            navigate={back_path(@from, @list_query)}
            id="cancel-exercise"
            class="outline-button"
          >
            {gettext("common.cancel")}
          </.link>
          <button
            :if={!@read_only?}
            type="submit"
            form="exercise-form"
            id="save-exercise"
            class="primary-button"
            phx-disable-with={gettext("exercise.saving")}
          >
            {gettext("exercise.save")}
          </button>
        </:aside>
      </.page_header>

      <.limit_notice
        :if={@limit_notice}
        id="exercise-limit-notice"
        kind={:exercises}
        limit={@limit_notice.limit}
        count={@limit_notice.count}
      />

      <LimitComponents.pro_notice :if={@pro_notice} id="pro-notice" part={@pro_notice} />

      <.limit_notice
        :if={@read_only?}
        id="exercise-read-only-notice"
        kind={:read_only_exercise}
        limit={@exercises_limit}
      />

      <div class="exercise-editor">
        <.form
          for={@form}
          id="exercise-form"
          class="exercise-form"
          novalidate
          phx-change="validate"
          phx-submit="save"
          phx-auto-recover="recover"
          phx-hook="ExerciseEditor"
          data-failed-message={gettext("exercises.delete_failed")}
          data-baseline={baseline_json(@exercise || @prefill)}
        >
          <%!-- A read-only exercise (Free, over the limit) is shown with every field disabled; the
               clips, tablatures, chords and diagram stay listed. Delete is outside it. --%>
          <fieldset
            id="exercise-fields"
            class="contents"
            disabled={@read_only?}
            data-read-only={to_string(@read_only?)}
          >
            <section id="exercise-info" class="card" aria-labelledby="exercise-info-heading">
              <h2 id="exercise-info-heading">{gettext("editor.info.title")}</h2>

              <.text_field
                field={@form[:name]}
                label={gettext("exercise.field.name")}
                autocomplete="off"
              />

              <fieldset id="exercise-category" class="field">
                <legend class="field-label">{gettext("exercise.field.category")}</legend>
                <.category_chip
                  :for={category <- Category.all()}
                  variant={:radio}
                  category={category}
                  id={"exercise_category_#{category}"}
                  name={@form[:category].name}
                  checked={@form[:category].value in [category, Atom.to_string(category)]}
                  invalid={@form[:category].errors != []}
                />
                <.field_errors field={@form[:category]} />
              </fieldset>

              <div class="stepper-group">
                <.stepper
                  id="stepper-duration"
                  field={@form[:default_duration_minutes]}
                  label={gettext("exercise.field.duration")}
                  unit={gettext("exercise.unit.minutes")}
                  min={5}
                  max={120}
                  step={5}
                />
                <.stepper
                  id="stepper-start-bpm"
                  field={@form[:default_start_bpm]}
                  label={gettext("exercise.field.start_bpm")}
                  unit={gettext("exercise.unit.bpm")}
                  min={40}
                  max={240}
                />
                <.stepper
                  id="stepper-target-bpm"
                  field={@form[:default_target_bpm]}
                  label={gettext("exercise.field.target_bpm")}
                  unit={gettext("exercise.unit.bpm")}
                  min={40}
                  max={240}
                />
              </div>

              <div class="field">
                <label for={@form[:instructions].id} class="field-label">
                  {gettext("exercise.field.instructions")}
                </label>
                <textarea
                  id={@form[:instructions].id}
                  name={@form[:instructions].name}
                  rows="3"
                  placeholder={gettext("exercise.field.instructions_placeholder")}
                  aria-describedby={describedby(@form[:instructions])}
                  aria-invalid={@form[:instructions].errors != [] && "true"}
                >{Phoenix.HTML.Form.normalize_value("textarea", @form[:instructions].value)}</textarea>
                <.field_errors field={@form[:instructions]} />
              </div>
            </section>

            <.clip_section
              clips={@clips}
              clip_form={@clip_form}
              announcement={@clip_announcement}
              alert={@clip_alert}
              max={@max_clips}
              locked_tools={@locked_tools}
            />

            <.audio_section
              items={@audio_items}
              audio_form={@audio_form}
              announcement={@audio_announcement}
              alert={@audio_alert}
              max={@max_audio}
              locked_tools={@locked_tools}
            />

            <.tablature_section
              form={@form}
              max={@max_tablatures}
              stored_count={stored_tablature_count(@exercise)}
              initial={
                @tablature_draft || Tablature.to_payload(@exercise || @prefill || base_defaults())
              }
            />

            <.chord_section
              form={@form}
              initial={chords_initial(@chords_draft, @exercise || @prefill || base_defaults())}
              label_mode={
                label_mode_initial(@label_mode_draft, @exercise || @prefill || base_defaults())
              }
            />

            <.fretboard_section
              form={@form}
              initial={fretboard_initial(@fretboard_draft, @exercise || @prefill || base_defaults())}
              tuning={to_string((@exercise || @prefill || base_defaults()).tuning)}
              locked_tools={@locked_tools}
            />
          </fieldset>

          <%!-- Sticky at the bottom of the viewport once the header's Save has scrolled out of
               view (#52, #59 G), so Save is in reach on a long page and the two Save buttons are
               never in view together. The client sets `data-sticky`. --%>
          <div
            id="exercise-editor-actions"
            class="form-actions exercise-editor-actions"
            phx-mounted={JS.ignore_attributes(["data-sticky"])}
          >
            <div
              id="exercise-save-indicator"
              class="save-indicator"
              role="status"
              phx-update="ignore"
              data-view-href={~p"/exercises?#{@list_query}"}
            >
            </div>
            <.two_press_delete_button
              :if={@exercise}
              id="delete-exercise"
              exercise={@exercise}
            />
            <div class="exercise-editor-actions-main">
              <.link
                navigate={back_path(@from, @list_query)}
                id="cancel-exercise-bottom"
                class="outline-button"
              >
                {gettext("common.cancel")}
              </.link>
              <button
                :if={!@read_only?}
                type="submit"
                id="save-exercise-bottom"
                class="primary-button"
                phx-disable-with={gettext("exercise.saving")}
              >
                {gettext("exercise.save")}
              </button>
            </div>
          </div>

          <div id="exercise-alert" role="alert" class="exercise-alert">
            <%= cond do %>
              <% @confirm == :stale -> %>
                <p>{gettext("exercise.stale.body")}</p>
              <% @confirm == :deleted_elsewhere -> %>
                <p>{gettext("exercise.deleted_elsewhere.body")}</p>
                <div class="form-actions">
                  <button
                    type="button"
                    id="save-as-new"
                    class="primary-button"
                    phx-click="save_as_new"
                  >
                    {gettext("exercise.save_as_new")}
                  </button>
                  <.link
                    navigate={back_path(@from, @list_query)}
                    id="deleted-elsewhere-back"
                    class="secondary-link"
                  >
                    {gettext("exercise.back_to_list")}
                  </.link>
                </div>
              <% true -> %>
            <% end %>
          </div>

          <div id="exercise-announcer" class="sr-only" role="status" phx-update="ignore"></div>

          <div id="exercise-status" role="status" class="exercise-status">
            <%= if @saved? do %>
              <p :if={:duplicate_name in @warnings} class="exercise-warning">
                {gettext("exercise.duplicate_name_warning")}
              </p>
            <% end %>
          </div>
        </.form>
        <form id="clip-form" phx-change="validate_clip" phx-submit="add_clip" novalidate></form>
        <form id="audio-form" phx-change="validate_audio" phx-submit="add_audio" novalidate></form>

        <.tablature_dialogs />

        <.confirm_dialog
          id="unsaved-changes-dialog"
          title={gettext("exercise.unsaved.title")}
          body={gettext("exercise.unsaved.body")}
        >
          <:actions>
            <button type="button" id="unsaved-stay" class="primary-button" autofocus>
              {gettext("exercise.unsaved.stay")}
            </button>
            <button type="button" id="unsaved-discard" class="secondary-button">
              {gettext("exercise.unsaved.discard")}
            </button>
          </:actions>
        </.confirm_dialog>

        <.confirm_dialog
          :if={@exercise}
          id="stale-exercise-dialog"
          title={gettext("exercise.stale.title")}
          body={gettext("exercise.stale.body")}
        >
          <:actions>
            <button
              type="button"
              id="stale-reload"
              class="primary-button"
              autofocus
              phx-click={
                JS.push("reload") |> JS.dispatch("gr:close-dialog", to: "#stale-exercise-dialog")
              }
            >
              {gettext("exercise.stale.reload")}
            </button>
            <button
              type="button"
              id="stale-overwrite"
              class="secondary-button"
              phx-click={
                JS.push("overwrite") |> JS.dispatch("gr:close-dialog", to: "#stale-exercise-dialog")
              }
            >
              {gettext("exercise.stale.overwrite")}
            </button>
          </:actions>
        </.confirm_dialog>

        <.summary_panel
          clips={@clips}
          audio={@audio_items}
          category={summary_category(@form)}
          name={to_string(@form[:name].value)}
          duration={summary_number(@form[:default_duration_minutes])}
          start_bpm={summary_number(@form[:default_start_bpm])}
          target_bpm={summary_number(@form[:default_target_bpm])}
          tablature_written?={
            Tablature.has_notes?(@exercise || @prefill || base_defaults()) or
              draft_has_notes?(@tablature_draft)
          }
          chords={length(chords_initial(@chords_draft, @exercise || @prefill || base_defaults()))}
        />
      </div>
    </Layouts.frame>
    """
  end

  attr :field, Phoenix.HTML.FormField, required: true
  attr :label, :string, required: true
  attr :type, :string, default: "text"
  attr :unit, :string, default: nil
  attr :rest, :global, include: ~w(step min max autocomplete)

  defp text_field(assigns) do
    ~H"""
    <div class="field">
      <label for={@field.id} class="field-label">{@label}</label>
      <div class="field-control">
        <input
          type={@type}
          id={@field.id}
          name={@field.name}
          value={Phoenix.HTML.Form.normalize_value(@type, @field.value)}
          aria-invalid={@field.errors != [] && "true"}
          aria-describedby={describedby(@field)}
          {@rest}
        />
        <span :if={@unit} class="field-unit">{@unit}</span>
      </div>
      <.field_errors field={@field} />
    </div>
    """
  end

  attr :field, Phoenix.HTML.FormField, required: true

  defp field_errors(assigns) do
    ~H"""
    <p :for={error <- Enum.take(@field.errors, 1)} id={"#{@field.id}_error"} class="field-error">
      {translate_error(error)}
    </p>
    """
  end

  defp describedby(field, extra \\ nil) do
    case Enum.reject([extra, field.errors != [] && "#{field.id}_error"], &(!&1)) do
      [] -> nil
      ids -> Enum.join(ids, " ")
    end
  end

  defp summary_category(form) do
    case Category.parse(form[:category].value) do
      nil -> :technique
      category -> category
    end
  end

  defp summary_number(field) do
    case Integer.parse(to_string(field.value)) do
      {number, _} -> number
      :error -> 0
    end
  end
end
