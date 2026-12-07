defmodule GuitarRitualWeb.ExerciseEditorLive do
  @moduledoc """
  Create and edit one exercise (contracts/ui-screens.md § 2).

  The summary beside the form is written by the `ExerciseEditor` hook, so typing never waits
  for the server. Validation errors appear only after a save attempt.
  """
  use GuitarRitualWeb, :live_view

  require Logger

  import GuitarRitualWeb.ExerciseComponents

  alias GuitarRitual.Exercises
  alias GuitarRitual.Exercises.{Category, Exercise}

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     assign(socket,
       exercise: nil,
       lock_version: nil,
       list_query: %{},
       attempted?: false,
       saved?: false,
       confirm: nil,
       save_state: nil,
       last_params: nil,
       warnings: []
     )}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    socket = assign(socket, :list_query, list_query(params))

    case socket.assigns.live_action do
      :new -> {:noreply, load_new(socket)}
      :edit -> {:noreply, load_stored(socket, params["id"])}
    end
  end

  defp load_new(socket) do
    exercise = struct(Exercise, Exercises.new_exercise_defaults())

    socket
    |> assign(page_title: gettext("page_title.exercise_new"))
    |> assign(exercise: nil, lock_version: nil, attempted?: false, saved?: false, warnings: [])
    |> assign(confirm: nil, save_state: nil, last_params: nil)
    |> assign_form(Exercises.change_exercise(exercise))
  end

  # After the first save the editor patches to the stored exercise; it already holds it.
  defp load_stored(%{assigns: %{exercise: %Exercise{id: id}}} = socket, id),
    do: assign(socket, :page_title, gettext("page_title.exercise_edit"))

  defp load_stored(socket, id) do
    case Exercises.get_exercise(socket.assigns.current_scope, id) do
      nil ->
        raise Ecto.NoResultsError, queryable: Exercise

      exercise ->
        socket
        |> assign(page_title: gettext("page_title.exercise_edit"))
        |> assign(exercise: exercise, lock_version: exercise.lock_version)
        |> assign(attempted?: false, saved?: false, warnings: [])
        |> assign(confirm: nil, save_state: nil, last_params: nil)
        |> assign_form(Exercises.change_exercise(exercise))
    end
  end

  @impl true
  def handle_event("validate", %{"exercise" => params}, socket) do
    changeset = Exercises.change_exercise(base(socket), params)

    {:noreply,
     socket
     |> assign(saved?: false, warnings: [], last_params: params)
     |> assign_form(changeset, socket.assigns.attempted?)}
  end

  def handle_event("save", %{"exercise" => params}, socket),
    do: {:noreply, attempt_save(socket, params, socket.assigns.lock_version)}

  def handle_event("reload", _params, %{assigns: %{exercise: %Exercise{} = exercise}} = socket) do
    case Exercises.get_exercise(socket.assigns.current_scope, exercise.id) do
      nil ->
        {:noreply, assign(socket, confirm: :deleted_elsewhere, save_state: nil)}

      latest ->
        {:noreply,
         socket
         |> assign(exercise: latest, lock_version: latest.lock_version)
         |> assign(attempted?: false, saved?: false, warnings: [])
         |> assign(confirm: nil, save_state: nil, last_params: nil)
         |> assign_form(Exercises.change_exercise(latest))}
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

  def handle_event("request_delete", _params, %{assigns: %{exercise: %Exercise{}}} = socket),
    do: {:noreply, assign(socket, :confirm, :delete)}

  def handle_event("cancel_delete", _params, socket),
    do: {:noreply, assign(socket, :confirm, nil)}

  def handle_event(
        "confirm_delete",
        _params,
        %{assigns: %{exercise: %Exercise{} = exercise}} = socket
      ) do
    flash =
      case Exercises.delete_exercise(socket.assigns.current_scope, exercise.id) do
        :ok -> gettext("exercise.deleted")
        {:error, :not_found} -> gettext("exercise.already_deleted")
      end

    {:noreply,
     socket
     |> assign(:confirm, nil)
     |> put_flash(:info, flash)
     |> push_navigate(to: ~p"/exercises?#{socket.assigns.list_query}")}
  end

  def handle_event(event, _params, socket) when event in ~w(confirm_delete request_delete),
    do: {:noreply, socket}

  defp attempt_save(socket, params, version) do
    socket = assign(socket, last_params: params, save_state: nil)

    case persist(socket, params, version) do
      {:ok, exercise, warnings} ->
        socket |> assign(confirm: nil) |> saved(exercise, warnings)

      {:error, %Ecto.Changeset{} = changeset} ->
        socket
        |> assign(attempted?: true, saved?: false, warnings: [], confirm: nil)
        |> assign_form(changeset, true)
        |> push_event("exercise:focus_invalid", %{})

      {:error, :stale, _latest} ->
        socket
        |> assign(confirm: :stale, saved?: false, warnings: [])
        |> assign_form(Exercises.change_exercise(base(socket), params))
        |> push_event("exercise:open_dialog", %{id: "stale-exercise-dialog"})

      {:error, :not_found} ->
        socket
        |> assign(confirm: :deleted_elsewhere, saved?: false, warnings: [])
        |> assign_form(Exercises.change_exercise(base(socket), params))

      :failed ->
        socket
        |> assign(save_state: :failed, saved?: false, warnings: [])
        |> assign_form(Exercises.change_exercise(base(socket), params))
    end
  end

  # Writes are single statements, so a failure stores nothing partial (R-06). Only the
  # exception module is logged; its message and the params can echo exercise content.
  defp persist(socket, params, version) do
    scope = socket.assigns.current_scope

    try do
      case socket.assigns.exercise do
        nil -> Exercises.create_exercise(scope, params)
        exercise -> Exercises.update_exercise(scope, exercise.id, version, params)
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
      |> assign_form(Exercises.change_exercise(exercise))

    if created?,
      do:
        push_patch(socket,
          to: ~p"/exercises/#{exercise.id}?#{socket.assigns.list_query}",
          replace: true
        ),
      else: socket
  end

  defp base(%{assigns: %{exercise: nil}}),
    do: struct(Exercise, Exercises.new_exercise_defaults())

  defp base(%{assigns: %{exercise: exercise}}), do: exercise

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
      "instructions" => exercise.instructions || ""
    })
  end

  defp assign_form(socket, changeset, show_errors? \\ false) do
    changeset = if show_errors?, do: %{changeset | action: :validate}, else: changeset
    assign(socket, :form, to_form(changeset, as: :exercise))
  end

  defp list_query(params) do
    q = params |> Map.get("q", "") |> to_string() |> String.slice(0, 200)
    category = params |> Map.get("category") |> Category.parse()

    %{}
    |> then(&if(String.trim(q) == "", do: &1, else: Map.put(&1, "q", q)))
    |> then(&if(category, do: Map.put(&1, "category", Atom.to_string(category)), else: &1))
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.frame
      current_scope={@current_scope}
      current_destination={@current_destination}
      flash={@flash}
    >
      <h1 id="exercise-editor-heading">
        {if @live_action == :new,
          do: gettext("exercise.editor.new_heading"),
          else: gettext("exercise.editor.edit_heading")}
      </h1>

      <div class="exercise-editor">
        <.form
          for={@form}
          id="exercise-form"
          class="exercise-form"
          novalidate
          phx-change="validate"
          phx-submit="save"
          phx-hook="ExerciseEditor"
          data-baseline={baseline_json(@exercise)}
        >
          <template id="exercise-offline-message">{gettext("exercise.save.failed")}</template>
          <.text_field
            field={@form[:name]}
            label={gettext("exercise.field.name")}
            autocomplete="off"
          />

          <fieldset id="exercise-category" class="field">
            <legend>{gettext("exercise.field.category")}</legend>
            <label :for={category <- Category.all()} class="category-option">
              <input
                type="radio"
                name={@form[:category].name}
                id={"exercise_category_#{category}"}
                value={category}
                checked={@form[:category].value in [category, Atom.to_string(category)]}
                aria-invalid={@form[:category].errors != [] && "true"}
              />
              <.category_badge category={category} />
            </label>
            <.field_errors field={@form[:category]} />
          </fieldset>

          <.text_field
            field={@form[:default_duration_minutes]}
            type="number"
            label={gettext("exercise.field.duration")}
            unit={gettext("exercise.unit.minutes")}
            step="5"
            min="5"
            max="120"
          />
          <.text_field
            field={@form[:default_start_bpm]}
            type="number"
            label={gettext("exercise.field.start_bpm")}
            unit={gettext("exercise.unit.bpm")}
            step="1"
            min="40"
            max="240"
          />
          <.text_field
            field={@form[:default_target_bpm]}
            type="number"
            label={gettext("exercise.field.target_bpm")}
            unit={gettext("exercise.unit.bpm")}
            step="1"
            min="40"
            max="240"
          />

          <div class="field">
            <label for={@form[:instructions].id}>{gettext("exercise.field.instructions")}</label>
            <p id="exercise_instructions_hint" class="muted">
              {gettext("exercise.field.instructions_hint")}
            </p>
            <textarea
              id={@form[:instructions].id}
              name={@form[:instructions].name}
              rows="8"
              aria-describedby={describedby(@form[:instructions], "exercise_instructions_hint")}
              aria-invalid={@form[:instructions].errors != [] && "true"}
            >{Phoenix.HTML.Form.normalize_value("textarea", @form[:instructions].value)}</textarea>
            <.field_errors field={@form[:instructions]} />
          </div>

          <div class="form-actions">
            <button
              type="submit"
              id="save-exercise"
              class="primary-button"
              phx-disable-with={gettext("exercise.saving")}
            >
              {gettext("exercise.save")}
            </button>
            <.link
              navigate={~p"/exercises?#{@list_query}"}
              id="back-to-list"
              class="secondary-link"
            >
              {gettext("exercise.back_to_list")}
            </.link>
            <button
              :if={@exercise}
              type="button"
              id="delete-exercise"
              class="secondary-button"
              phx-click={
                JS.push("request_delete")
                |> JS.dispatch("gr:open-dialog", to: "#delete-exercise-dialog")
              }
            >
              {gettext("exercise.delete")}
            </button>
          </div>

          <div id="exercise-alert" role="alert" class="exercise-alert">
            <%= cond do %>
              <% @save_state == :failed -> %>
                <p>{gettext("exercise.save.failed")}</p>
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
                    navigate={~p"/exercises?#{@list_query}"}
                    id="deleted-elsewhere-back"
                    class="secondary-link"
                  >
                    {gettext("exercise.back_to_list")}
                  </.link>
                </div>
              <% true -> %>
            <% end %>
          </div>

          <div id="exercise-status" role="status" class="exercise-status">
            <%= if @saved? do %>
              <p>{gettext("exercise.saved")}</p>
              <p :if={:duplicate_name in @warnings} class="exercise-warning">
                {gettext("exercise.duplicate_name_warning")}
              </p>
            <% end %>
          </div>
        </.form>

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
          id="delete-exercise-dialog"
          title={gettext("exercise.delete_confirm.title")}
          body={gettext("exercise.delete_confirm.body", name: @exercise.name)}
        >
          <:actions>
            <button
              type="button"
              id="cancel-delete"
              class="primary-button"
              autofocus
              phx-click={
                JS.push("cancel_delete")
                |> JS.dispatch("gr:close-dialog", to: "#delete-exercise-dialog")
              }
            >
              {gettext("exercise.cancel")}
            </button>
            <button
              type="button"
              id="confirm-delete"
              class="secondary-button"
              phx-click="confirm_delete"
            >
              {gettext("exercise.delete")}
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
          category={summary_category(@form)}
          name={to_string(@form[:name].value)}
          duration={summary_number(@form[:default_duration_minutes])}
          start_bpm={summary_number(@form[:default_start_bpm])}
          target_bpm={summary_number(@form[:default_target_bpm])}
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
      <label for={@field.id}>{@label}</label>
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
