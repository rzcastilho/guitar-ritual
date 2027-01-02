defmodule FretmonkWeb.ExerciseComponents do
  @moduledoc """
  Components shared by the exercise list and editor (contracts/ui-screens.md).
  """
  use Phoenix.Component
  use Gettext, backend: FretmonkWeb.Gettext

  use Phoenix.VerifiedRoutes, endpoint: FretmonkWeb.Endpoint, router: FretmonkWeb.Router

  import FretmonkWeb.CoreComponents, only: [icon: 1, translate_error: 1]
  import FretmonkWeb.LimitComponents, only: [limit_notice: 1]

  alias Fretmonk.Entitlements
  alias Fretmonk.Exercises.{AudioLink, Category, ClipTime, Exercise, YouTubeLink}
  alias Fretmonk.YouTube
  alias FretmonkWeb.Duration
  alias Phoenix.LiveView.JS

  @doc """
  A category name with its colour marker. The marker is decorative (`aria-hidden`);
  the visible name identifies the category.
  """
  attr :category, :atom, required: true
  attr :rest, :global

  def category_badge(assigns) do
    ~H"""
    <span class="category-badge" {@rest}>
      <span
        class="category-marker"
        aria-hidden="true"
        style={"background: var(#{Category.css_token(@category)})"}
      ></span>
      <span class="category-name">{Category.label(@category)}</span>
    </span>
    """
  end

  @doc """
  A category chip (02 § 2.1): the 12-point dot beside the category name, so colour is never the
  only cue. `category: nil` is the "All" chip, which has no dot.

  * `variant: :toggle` (default) is a `button[aria-pressed]` for the list filter; give it
    `phx-click` and `phx-value-category` through the global attributes.
  * `variant: :radio` is a `label` around a radio input for the editor's category field; it is
    `checked` when selected and keeps the native radio-group keyboard behavior.
  """
  attr :category, :atom, default: nil
  attr :variant, :atom, values: [:toggle, :radio], default: :toggle
  attr :id, :string, default: nil

  attr :compact, :boolean,
    default: false,
    doc: "toggle variant: the 36-point chip of the plan library"

  attr :pressed, :boolean, default: false, doc: "toggle variant: the chip is the active filter"

  attr :marker, :boolean,
    default: true,
    doc: "toggle variant: the category dot; filter chips of the list and the library omit it"

  attr :checked, :boolean, default: false, doc: "radio variant: the radio is selected"
  attr :name, :string, default: nil, doc: "radio variant: the input name"
  attr :invalid, :boolean, default: false, doc: "radio variant: marks the input `aria-invalid`"
  attr :rest, :global

  def category_chip(%{variant: :radio} = assigns) do
    ~H"""
    <label class="chip category-option" {@rest}>
      <input
        type="radio"
        name={@name}
        id={@id}
        value={@category}
        checked={@checked}
        aria-invalid={@invalid && "true"}
      />
      <.chip_content category={@category} />
    </label>
    """
  end

  def category_chip(assigns) do
    ~H"""
    <button
      type="button"
      id={@id}
      class={["chip", @compact && "chip-compact"]}
      aria-pressed={to_string(@pressed)}
      {@rest}
    >
      <.chip_content category={@category} marker={@marker} />
    </button>
    """
  end

  attr :category, :atom, default: nil
  attr :marker, :boolean, default: true

  defp chip_content(%{category: nil} = assigns) do
    ~H"""
    <span class="category-name">{gettext("exercises.filter.all")}</span>
    """
  end

  defp chip_content(assigns) do
    ~H"""
    <span
      :if={@marker}
      class="category-marker"
      aria-hidden="true"
      style={"background: var(#{Category.css_token(@category)})"}
    ></span>
    <span class="category-name">{Category.label(@category)}</span>
    """
  end

  @doc """
  A group of the exercise list (03 § 16.2): an `h2`, one sentence, the rows, and a card with
  `empty` when `empty?`. `id` names the section; the heading is `{id}-heading`.
  """
  attr :id, :string, required: true
  attr :title, :string, required: true
  attr :text, :string, required: true
  attr :empty, :string, required: true
  attr :empty?, :boolean, default: false
  slot :inner_block, required: true

  def exercise_group(assigns) do
    ~H"""
    <section id={@id} class="exercise-group" aria-labelledby={"#{@id}-heading"}>
      <div class="exercise-group-header">
        <h2 id={"#{@id}-heading"} class="exercise-group-title">{@title}</h2>
        <p class="exercise-group-text">{@text}</p>
      </div>
      {render_slot(@inner_block)}
      <p :if={@empty?} id={"#{@id}-empty"} class="exercise-group-empty">{@empty}</p>
    </section>
    """
  end

  @doc """
  One row of the exercise list (03 § 16.3): the category dot as a leading column, then identity,
  defaults, material and actions as wrapping columns. An own exercise is tagged "Yours" and offers
  Edit and Delete; a team template is tagged "Template", sits on the page background and offers
  only Customize, never a delete control. `list_query` is the list's filters, carried by the links
  so the editor's "Back to list" restores the view.
  """
  attr :id, :string, required: true
  attr :exercise, :map, required: true
  attr :list_query, :map, default: %{}

  def exercise_row(assigns) do
    exercise = assigns.exercise

    assigns =
      assign(assigns,
        origin: Exercise.origin(exercise),
        edit_path: ~p"/exercises/#{exercise.id}?#{assigns.list_query}",
        customize_path: ~p"/exercises/new?#{Map.put(assigns.list_query, "template", exercise.id)}"
      )

    ~H"""
    <li id={@id} class="exercise-row" data-origin={@origin}>
      <div class="exercise-row-col exercise-row-col-identity">
        <div class="exercise-row-title">
          <span
            class="category-marker exercise-row-dot"
            aria-hidden="true"
            style={"background: var(#{Category.css_token(@exercise.category)})"}
          ></span>
          <h3 id={"exercise-name-#{@exercise.id}"} class="exercise-row-name" data-user-data>
            {@exercise.name}
          </h3>
          <.origin_tag origin={@origin} id={"exercise-tag-#{@exercise.id}"} />
          <FretmonkWeb.LimitComponents.read_only_tag
            :if={@exercise.read_only?}
            id={"exercise-read-only-tag-#{@exercise.id}"}
          />
        </div>
        <p id={"exercise-meta-#{@exercise.id}"} class="exercise-row-meta">
          {gettext("exercises.row.meta",
            category: Category.label(@exercise.category),
            origin: row_origin_text(@exercise, @origin)
          )}
        </p>
      </div>
      <div class="exercise-row-col exercise-row-col-defaults">
        <p class="exercise-row-defaults fm-numeral">
          {gettext("exercises.row.defaults",
            duration: Duration.format_block(@exercise.default_duration_minutes),
            start: @exercise.default_start_bpm,
            target: @exercise.default_target_bpm
          )}
        </p>
        <p class="exercise-row-caption">{gettext("exercises.defaults")}</p>
      </div>
      <div class="exercise-row-col exercise-row-col-material">
        <p class="exercise-row-material">
          {material_text(%{
            clips: @exercise.clip_count,
            audio: @exercise.audio_count,
            tablature?: @exercise.has_tablature,
            chords: @exercise.chord_count,
            fretboard?: @exercise.has_fretboard
          })}
        </p>
        <p class="exercise-row-caption">{gettext("exercises.material")}</p>
      </div>
      <div class="exercise-row-col exercise-row-col-actions">
        <%= if @origin == :own do %>
          <a
            id={"edit-#{@exercise.id}"}
            href={@edit_path}
            class="outline-button button-compact"
            aria-label={gettext("exercises.edit_named", name: @exercise.name)}
          >
            {gettext("common.edit")}
          </a>
          <.two_press_delete_button id={"delete-#{@exercise.id}"} exercise={@exercise} />
        <% else %>
          <a
            id={"customize-#{@exercise.id}"}
            href={@customize_path}
            class="outline-button button-compact"
            aria-label={gettext("exercise.template.customize_named", name: @exercise.name)}
          >
            {gettext("exercise.template.customize")}
          </a>
        <% end %>
      </div>
    </li>
    """
  end

  @doc """
  The origin tag after an exercise name (03 § 16.3): "Yours" on an own exercise, "Template" with
  a copy icon on a team template. The word carries the meaning; the border colour only repeats it.
  """
  attr :origin, :atom, values: [:own, :template], required: true
  attr :rest, :global

  def origin_tag(assigns) do
    ~H"""
    <span class="origin-tag" data-origin={@origin} {@rest}>
      <.icon :if={@origin == :template} name="hero-square-2-stack" class="origin-tag-icon" />
      {if @origin == :own, do: gettext("exercises.tag.own"), else: gettext("exercises.tag.template")}
    </span>
    """
  end

  # "created by you" / "customized from a template" / "copied from the gallery"; "Fretmonk team", plus
  # "you have your own version" when the user has a copy of the template.
  defp row_origin_text(exercise, :own) do
    case Exercise.provenance(exercise) do
      :team_copy -> gettext("exercises.origin.customized")
      :community_copy -> origin_note_text(exercise)
      _created -> gettext("exercises.origin.created")
    end
  end

  defp row_origin_text(exercise, :template) do
    if exercise.has_own_version,
      do:
        gettext("exercises.origin.team_with_own_version",
          team: gettext("exercises.origin.team"),
          note: gettext("exercises.origin.has_own_version")
        ),
      else: gettext("exercises.origin.team")
  end

  @doc """
  The two-press delete button (contracts/ui-exercise-list.md § 4) with its impact and alert slots.
  `assets/js/two_press_delete.ts` owns `data-state`, `data-ready`, the labels and `aria-describedby` once the
  page is live, so LiveView patches ignore those attributes. `id` is the button's id; the slots
  take the exercise id.
  """
  attr :id, :string, required: true
  attr :exercise, :map, required: true

  def two_press_delete_button(assigns) do
    ~H"""
    <button
      type="button"
      id={@id}
      class="delete-button outline-button button-compact"
      data-two-press-delete
      data-exercise-id={@exercise.id}
      data-state="idle"
      aria-label={gettext("exercises.delete_named", name: @exercise.name)}
      data-idle-label={gettext("exercises.delete_named", name: @exercise.name)}
      data-confirm-label={gettext("exercises.confirm_delete_named", name: @exercise.name)}
      phx-mounted={
        JS.ignore_attributes([
          "data-state",
          "data-ready",
          "aria-label",
          "aria-describedby",
          "aria-disabled"
        ])
      }
    >
      <span class="delete-idle">{gettext("common.delete")}</span>
      <span class="delete-armed">{gettext("common.confirm_delete")}</span>
    </button>
    <span id={"delete-impact-#{@exercise.id}"} class="delete-impact"></span>
    <p id={"delete-error-#{@exercise.id}"} class="field-error" role="alert"></p>
    """
  end

  @doc """
  The origin of a library row: a text label (never colour alone) telling a team template
  from the user's own exercise.
  """
  attr :origin, :atom, values: [:own, :template], required: true
  attr :rest, :global

  def origin_badge(assigns) do
    ~H"""
    <span class="origin-badge" data-role="origin-badge" data-origin={@origin} {@rest}>
      {origin_label(@origin)}
    </span>
    """
  end

  @doc """
  The provenance note of an own exercise copied from elsewhere (text, not colour): "Your copy of a
  team template" or "Copied from the gallery · author". Nothing for a team template (its badge says
  so) or an exercise the user created. Shared by the plan picker and the exercise editor.
  """
  attr :exercise, :map, required: true
  attr :rest, :global

  def origin_note(assigns) do
    assigns = assign(assigns, :provenance, Exercise.provenance(assigns.exercise))

    ~H"""
    <span
      :if={@provenance in [:team_copy, :community_copy]}
      data-role="origin-note"
      data-provenance={@provenance}
      {@rest}
    >
      {origin_note_text(@exercise)}
    </span>
    """
  end

  defp origin_note_text(exercise) do
    case Exercise.provenance(exercise) do
      :community_copy ->
        gettext("exercise.origin.from_community", author: exercise.source_author)

      _team_copy ->
        gettext("exercise.origin.from_team")
    end
  end

  defp origin_label(:template), do: gettext("exercise.origin.template")
  defp origin_label(:own), do: gettext("exercise.origin.own")

  @doc """
  The read-only view of a team template (contracts/ui-library.md § 2). Instructions are shown
  as escaped plain text with their line breaks; there is no form, Save, Delete or clip list.
  """
  attr :template, :map, required: true
  attr :customize_path, :string, required: true
  attr :back_path, :string, required: true
  attr :tablatures, :list, default: nil
  attr :chords, :list, default: []
  attr :chord_label_mode, :string, default: "notes"
  attr :fretboard, :map, default: nil

  def template_view(assigns) do
    ~H"""
    <section id="template-view" class="template-view" aria-labelledby="template-name">
      <p><.origin_badge origin={:template} id="template-origin" /></p>
      <h1 id="template-name" data-user-data>{@template.name}</h1>
      <p id="template-category"><.category_badge category={@template.category} /></p>
      <p id="template-duration" class="fm-numeral">
        {Duration.format_block(@template.default_duration_minutes)}
      </p>
      <p id="template-tempos" class="fm-numeral">
        {gettext("exercise.tempo_range",
          start: @template.default_start_bpm,
          target: @template.default_target_bpm
        )}
      </p>
      <h2 id="template-instructions-heading">{gettext("exercise.template.instructions_heading")}</h2>
      <p
        id="template-instructions"
        class="template-instructions"
        data-user-data
        aria-labelledby="template-instructions-heading"
      >
        <%= if String.trim(@template.instructions || "") == "" do %>
          {gettext("exercise.template.no_instructions")}
        <% else %>
          {@template.instructions}
        <% end %>
      </p>
      <.material_view
        clips={Map.get(@template, :clips, [])}
        audio_items={Map.get(@template, :audio_items, [])}
        tablatures={@tablatures}
        tuning={to_string(Map.get(@template, :tuning) || :standard)}
        chords={@chords}
        chord_label_mode={@chord_label_mode}
        fretboard={@fretboard}
      />
      <div class="template-actions">
        <.link
          id="template-customize"
          navigate={@customize_path}
          class="outline-button"
          aria-label={gettext("exercise.template.customize_named", name: @template.name)}
        >
          {gettext("exercise.template.customize")}
        </.link>
        <.link
          id="template-back"
          navigate={@back_path}
          class="secondary-link"
        >
          {gettext("exercise.template.back")}
        </.link>
      </div>
    </section>
    """
  end

  @doc """
  The read-only material of a template (contracts/ui-material-views.md § 1): videos, audio,
  tablature and diagram, each shown only when present. Renders nothing when there is none.
  """
  attr :id, :string, default: "template-material"
  attr :clips, :list, default: []
  attr :audio_items, :list, default: []
  attr :tablatures, :list, default: nil
  attr :tuning, :string, default: "standard"
  attr :chords, :list, default: []
  attr :chord_label_mode, :string, default: "notes"
  attr :fretboard, :map, default: nil

  def material_view(assigns) do
    assigns =
      assign(assigns,
        clips: for(c <- assigns.clips, do: material_clip(c)),
        audio_items: for(a <- assigns.audio_items, do: material_audio(a))
      )

    ~H"""
    <section
      :if={
        @clips != [] or @audio_items != [] or @tablatures != nil or @chords != [] or
          @fretboard != nil
      }
      id={@id}
      class="material-view card"
      aria-labelledby={"#{@id}-heading"}
    >
      <h2 id={"#{@id}-heading"}>{gettext("exercise.template.material_heading")}</h2>
      <div :if={@clips != []} id={"#{@id}-clips"} class="material-part">
        <h3>{gettext("editor.video.title")}</h3>
        <ol id="template-clip-list" class="clip-list">
          <.clip_row
            :for={{clip, index} <- Enum.with_index(@clips)}
            clip={clip}
            index={index}
            read_only={true}
          />
        </ol>
        <div id="clip-preview" class="clip-preview" phx-hook="ClipPreview" phx-update="ignore" hidden>
        </div>
      </div>
      <div :if={@audio_items != []} id={"#{@id}-audio"} class="material-part">
        <h3>{gettext("audio.heading")}</h3>
        <ol id="template-audio-list" class="audio-list">
          <.audio_row
            :for={{item, index} <- Enum.with_index(@audio_items)}
            item={item}
            index={index}
            read_only={true}
          />
        </ol>
        <div
          id="audio-preview"
          class="audio-preview"
          phx-hook="AudioPreview"
          phx-update="ignore"
          hidden
        >
        </div>
      </div>
      <div :if={@tablatures} id={"#{@id}-tablature"} class="material-part">
        <h3>{gettext("tablature.heading")}</h3>
        <div
          id="template-tablature"
          phx-hook="MaterialView"
          phx-update="ignore"
          data-tablatures={Jason.encode!(@tablatures)}
          data-tuning={@tuning}
          data-unavailable={gettext("material.unavailable")}
        >
        </div>
      </div>
      <div :if={@chords != []} id={"#{@id}-chords"} class="material-part">
        <h3>{gettext("editor.chords.title")}</h3>
        <div
          id="template-chords"
          phx-hook="MaterialView"
          phx-update="ignore"
          data-chords={Jason.encode!(@chords)}
          data-chord-label-mode={@chord_label_mode}
          data-unavailable={gettext("material.unavailable")}
        >
        </div>
      </div>
      <div :if={@fretboard} id={"#{@id}-fretboard"} class="material-part">
        <h3>{gettext("fretboard.heading")}</h3>
        <div
          id="template-fretboard"
          phx-hook="MaterialView"
          phx-update="ignore"
          data-fretboard={Jason.encode!(@fretboard)}
          data-unavailable={gettext("material.unavailable")}
        >
        </div>
      </div>
    </section>
    """
  end

  defp material_clip(clip) do
    clip |> Map.from_struct() |> Map.merge(%{key: clip.id, status: :pending, title: nil})
  end

  defp material_audio(item), do: item |> Map.from_struct() |> Map.put(:key, item.id)

  @doc """
  The invitation shown when the user owns no exercise yet but templates are available:
  a way to create one and a hint about Customize.
  """
  attr :id, :string, default: "exercises-invitation"
  attr :new_path, :string, required: true
  attr :new_id, :string, default: "invitation-new-exercise"

  def invitation(assigns) do
    ~H"""
    <section id={@id} class="exercise-panel exercise-invitation">
      <h2>{gettext("exercises.invitation.title")}</h2>
      <p>{gettext("exercises.invitation.body")}</p>
      <p class="muted">{gettext("exercises.invitation.customize_hint")}</p>
      <a id={@new_id} href={@new_path} class="outline-button">
        {gettext("exercises.invitation.new_exercise")}
      </a>
    </section>
    """
  end

  @doc """
  The live summary of the exercise being edited. Its content is written by the
  `ExerciseEditor` hook, so the panel is `phx-update="ignore"`; the formatting
  templates and category labels come from `data-*` attributes.
  """
  attr :id, :string, default: "exercise-summary"
  attr :clips, :list, default: []
  attr :audio, :list, default: []
  attr :category, :atom, required: true
  attr :name, :string, default: ""
  attr :duration, :integer, required: true
  attr :start_bpm, :integer, required: true
  attr :target_bpm, :integer, required: true
  attr :tablature_written?, :boolean, default: false
  attr :fretboard_name, :string, default: nil
  attr :chords, :integer, default: 0

  def summary_panel(assigns) do
    assigns =
      assign(assigns,
        categories:
          Map.new(Category.all(), fn category ->
            {category, %{label: Category.label(category), token: Category.css_token(category)}}
          end)
      )

    ~H"""
    <aside
      id={@id}
      phx-update="ignore"
      aria-labelledby="exercise-summary-heading"
      class="exercise-summary card"
      data-categories={Jason.encode!(@categories)}
      data-untitled={gettext("exercise.summary.untitled")}
      data-fretboard-blank={gettext("fretboard.summary.blank")}
      data-tempo-template={gettext("exercise.tempo_range", start: "{start}", target: "{target}")}
    >
      <h2 id="exercise-summary-heading">{gettext("editor.summary.in_plan")}</h2>
      <div id="summary-block" class="plan-block-preview">
        <p id="summary-category">
          <.category_badge category={@category} />
        </p>
        <p id="summary-name" data-user-data>
          {if String.trim(@name) == "", do: gettext("exercise.summary.untitled"), else: @name}
        </p>
        <p class="plan-block-preview-meta fm-numeral">
          <span id="summary-duration">
            {Duration.format_block(@duration)}
          </span>
          <span id="summary-tempo">
            {gettext("exercise.tempo_range", start: @start_bpm, target: @target_bpm)}
          </span>
        </p>
      </div>
      <%!-- Two-column rows, one per kind of material (#52). --%>
      <table id="summary-material" class="summary-material">
        <caption>{gettext("editor.summary.material")}</caption>
        <tbody>
          <tr id="summary-clips-row">
            <th scope="row">{gettext("editor.summary.clips")}</th>
            <td id="summary-clips-count" class="fm-numeral" data-user-data>{length(@clips)}</td>
          </tr>
          <tr id="summary-audio-row">
            <th scope="row">{gettext("editor.summary.audio_links")}</th>
            <td id="summary-audio-count" class="fm-numeral" data-user-data>{length(@audio)}</td>
          </tr>
          <tr id="summary-tablature">
            <th scope="row" class="summary-tablature-label">{gettext("tablature.summary")}</th>
            <td id="summary-tablature-state">
              {if @tablature_written?,
                do: gettext("tablature.summary.written"),
                else: gettext("tablature.summary.blank")}
            </td>
          </tr>
          <tr id="summary-chords">
            <th scope="row" class="summary-tablature-label">{gettext("editor.summary.chords")}</th>
            <td id="summary-chords-state">
              {if @chords > 0,
                do:
                  ngettext(
                    "editor.summary.chords.count.one",
                    "editor.summary.chords.count.other",
                    @chords,
                    count: @chords
                  ),
                else: gettext("editor.summary.chords.none")}
            </td>
          </tr>
          <tr id="summary-fretboard">
            <th scope="row" class="summary-tablature-label">{gettext("fretboard.summary")}</th>
            <td id="summary-fretboard-state">
              {@fretboard_name || gettext("fretboard.summary.blank")}
            </td>
          </tr>
        </tbody>
      </table>
      <p id="summary-note" class="summary-note">{gettext("editor.summary.note")}</p>
    </aside>
    """
  end

  @doc """
  A number field between 44-point − and + buttons (contracts/ui-exercise-editor.md § 2).
  `assets/js/exercise_editor.ts` handles the buttons (`data-stepper-step`); the input stays a
  native number input, so typing and the arrow keys work without script. `id` names the
  wrapper; the buttons are `{id}-decrease` and `{id}-increase`.
  """
  attr :id, :string, required: true
  attr :field, Phoenix.HTML.FormField, required: true
  attr :label, :string, required: true
  attr :unit, :string, required: true
  attr :min, :integer, required: true
  attr :max, :integer, required: true
  attr :step, :integer, default: 1

  def stepper(assigns) do
    value = Phoenix.HTML.Form.normalize_value("number", assigns.field.value)
    number = with value when is_binary(value) <- value, {n, ""} <- Integer.parse(value), do: n

    assigns =
      assign(assigns,
        value: value,
        error: List.first(assigns.field.errors),
        at_min?: is_integer(number) and number <= assigns.min,
        at_max?: is_integer(number) and number >= assigns.max
      )

    ~H"""
    <div id={@id} class="stepper well">
      <label for={@field.id} class="field-label">{@label}</label>
      <div class="stepper-row">
        <button
          type="button"
          id={"#{@id}-decrease"}
          class="icon-button-circular"
          data-stepper-step="-1"
          aria-controls={@field.id}
          aria-label={gettext("common.decrease", label: @label)}
          disabled={@at_min?}
        >
          <.icon name="hero-minus" class="size-5" />
        </button>
        <span class="stepper-value">
          <input
            type="number"
            id={@field.id}
            name={@field.name}
            value={@value}
            min={@min}
            max={@max}
            step={@step}
            inputmode="numeric"
            class="stepper-input"
            aria-invalid={@error && "true"}
            aria-describedby={@error && "#{@field.id}_error"}
          />
          <span class="stepper-unit">{@unit}</span>
        </span>
        <button
          type="button"
          id={"#{@id}-increase"}
          class="icon-button-circular"
          data-stepper-step="1"
          aria-controls={@field.id}
          aria-label={gettext("common.increase", label: @label)}
          disabled={@at_max?}
        >
          <.icon name="hero-plus" class="size-5" />
        </button>
      </div>
      <p :if={@error} id={"#{@field.id}_error"} class="field-error">{translate_error(@error)}</p>
    </div>
    """
  end

  @doc """
  The material line of an exercise: the videos, audio, tablature, chords and fretboard parts, in that
  order, joined by the separator; "Instructions only" when there are none (R-05).
  """
  def material_text(%{} = material) do
    clips = count_of(material, :clips)
    audio = count_of(material, :audio)
    chords = count_of(material, :chords)

    parts =
      [
        clips > 0 &&
          ngettext(
            "exercise.material.part.videos.one",
            "exercise.material.part.videos.other",
            clips,
            count: clips
          ),
        audio > 0 &&
          ngettext(
            "exercise.material.part.audio.one",
            "exercise.material.part.audio.other",
            audio,
            count: audio
          ),
        Map.get(material, :tablature?) == true && gettext("exercise.material.part.tablature"),
        chords > 0 &&
          ngettext(
            "exercise.material.part.chords.one",
            "exercise.material.part.chords.other",
            chords,
            count: chords
          ),
        Map.get(material, :fretboard?) == true && gettext("exercise.material.part.fretboard")
      ]
      |> Enum.filter(&is_binary/1)

    case parts do
      [] -> gettext("exercise.material.instructions_only")
      parts -> Enum.join(parts, gettext("exercise.material.separator"))
    end
  end

  defp count_of(material, key) do
    case Map.get(material, key) do
      n when is_integer(n) and n > 0 -> n
      _ -> 0
    end
  end

  # Pre-pluralised strings for 0..20 clips, so the hook needs no plural rules (R-12).

  @doc """
  A confirmation dialog on a native `<dialog>`. It is opened by script (`showModal()`);
  `Esc` closes it.
  """
  attr :id, :string, required: true
  attr :title, :string, required: true
  attr :body, :string, required: true

  attr :close_click, :string,
    default: nil,
    doc: "selector of the button to click when the dialog is dismissed (e.g. with `Esc`)"

  slot :extra
  slot :actions, required: true

  def confirm_dialog(assigns) do
    ~H"""
    <dialog
      id={@id}
      class="confirm-dialog"
      data-close-click={@close_click}
      phx-mounted={JS.ignore_attributes(["open"])}
      aria-labelledby={"#{@id}-title"}
      aria-describedby={"#{@id}-body"}
    >
      <h2 id={"#{@id}-title"} class="confirm-dialog-title">{@title}</h2>
      <p id={"#{@id}-body"} class="confirm-dialog-text">{@body} {render_slot(@extra)}</p>
      <div class="confirm-dialog-actions">
        {render_slot(@actions)}
      </div>
    </dialog>
    """
  end

  @doc """
  The "Tablature" section of the editor (contracts/ui-tablature.md § 1). The staff, its controls
  and the hidden inputs live in `#tablature-editor`, which the `TablatureEditor` hook owns
  (`phx-update="ignore"`); everything around it is rendered by the server.

  `initial` is the payload the hook starts from (`tuning` and the list of `tablatures`).
  """
  attr :form, Phoenix.HTML.Form, required: true
  attr :initial, :map, required: true
  attr :stored_count, :integer, default: 0, doc: "how many tablatures the exercise stores now"

  attr :max, :any,
    default: nil,
    doc:
      "the account's tablature limit, rendered as `data-max-tablatures` (omitted when `:unlimited`)"

  def tablature_section(assigns) do
    error = Enum.at(assigns.form[:tablatures].errors ++ assigns.form[:tuning].errors, 0)

    assigns =
      assign(assigns,
        error: error,
        initial_json: Jason.encode!(assigns.initial),
        value_json: Jason.encode!(assigns.initial.tablatures)
      )

    ~H"""
    <section id="exercise-tablature" class="card" aria-labelledby="tablature-heading">
      <%!-- Title and meta line left, measure actions right (#52); the hook fills both slots. --%>
      <div class="section-header">
        <div class="section-header-main">
          <h2 id="tablature-heading">{gettext("tablature.heading")}</h2>
          <div id="tablature-meta-slot" phx-update="ignore"></div>
        </div>
        <div id="tablature-actions" phx-update="ignore"></div>
      </div>
      <p id="tablature-hint" class="field-hint">{gettext("tablature.hint")}</p>
      <p :if={@error} id="tablature-error" class="field-error" role="alert">
        {translate_error(@error)}
      </p>
      <.limit_notice
        :if={is_integer(@max) and Entitlements.at_limit?(@stored_count, @max)}
        id="tablatures-limit-notice"
        kind={:tablatures}
        limit={@max}
        count={@stored_count}
      />
      <div
        id="tablature-staff-anchor"
        tabindex="-1"
        aria-invalid={@error && "true"}
        aria-describedby={@error && "tablature-error"}
      >
        <div
          id="tablature-editor"
          phx-hook="TablatureEditor"
          phx-update="ignore"
          data-initial={@initial_json}
          data-max-tablatures={is_integer(@max) && @max}
        >
          <input type="hidden" id="exercise_tuning" name="exercise[tuning]" value={@initial.tuning} />
          <input
            type="hidden"
            id="exercise_tablatures"
            name="exercise[tablatures]"
            value={@value_json}
          />
        </div>
      </div>
    </section>
    """
  end

  @doc """
  The "Chord diagrams" section of the editor (contracts/ui.md § 1). The controls, the list and
  the hidden input live in `#chord-editor`, which the `ChordEditor` hook owns
  (`phx-update="ignore"`).

  `initial` is the stored list of chords.
  """
  attr :form, Phoenix.HTML.Form, required: true
  attr :initial, :list, default: []
  attr :label_mode, :string, default: "notes"

  def chord_section(assigns) do
    assigns =
      assign(assigns,
        error: Enum.at(assigns.form[:chords].errors, 0),
        value: Jason.encode!(assigns.initial)
      )

    ~H"""
    <section id="exercise-chords" class="card" aria-labelledby="chords-heading">
      <div class="section-head">
        <div class="section-head-main">
          <h2 id="chords-heading">{gettext("editor.chords.title")}</h2>
          <p id="chords-intro" class="section-intro">{gettext("editor.chords.intro")}</p>
        </div>
        <div id="chord-labels-slot" class="section-head-aside" phx-update="ignore"></div>
      </div>
      <p :if={@error} id="chords-error" class="field-error" role="alert">
        {translate_error(@error)}
      </p>
      <div
        id="chord-editor"
        phx-hook="ChordEditor"
        phx-update="ignore"
        data-initial={@value}
        data-label-mode={@label_mode}
      >
        <input type="hidden" id="exercise_chords" name="exercise[chords]" value={@value} />
        <input
          type="hidden"
          id="exercise_chord_label_mode"
          name="exercise[chord_label_mode]"
          value={@label_mode}
        />
      </div>
    </section>
    """
  end

  @doc """
  The "Fretboard" section of the editor (contracts/ui-fretboard.md § 1). The controls, the board
  and the hidden input live in `#fretboard-editor`, which the `FretboardEditor` hook owns
  (`phx-update="ignore"`).

  `initial` is the stored configuration (a map) or `nil` for Blank; `tuning` is the exercise's.
  """
  attr :form, Phoenix.HTML.Form, required: true
  attr :initial, :map, default: nil
  attr :tuning, :string, required: true

  attr :locked_tools, :string,
    default: "[]",
    doc: "the JSON list of the Pro tools the account lacks (feature 069), `\"[]\"` on Pro"

  def fretboard_section(assigns) do
    value = if assigns.initial, do: Jason.encode!(assigns.initial), else: "blank"

    # A refused Pro part is announced by the editor's `<.pro_notice>`, not by this field error.
    error =
      Enum.find(assigns.form[:fretboard].errors, fn {message, _opts} ->
        not String.starts_with?(message, "pro.error.")
      end)

    assigns = assign(assigns, error: error, value: value)

    ~H"""
    <section id="exercise-fretboard" class="card" aria-labelledby="fretboard-heading">
      <h2 id="fretboard-heading">{gettext("fretboard.heading")}</h2>
      <p id="fretboard-hint">{gettext("fretboard.hint")}</p>
      <p :if={@error} id="fretboard-error" class="field-error" role="alert">
        {translate_error(@error)}
      </p>
      <div
        id="fretboard-editor"
        phx-hook="FretboardEditor"
        phx-update="ignore"
        data-initial={@value}
        data-tuning={@tuning}
        data-locked-tools={@locked_tools}
      >
        <input type="hidden" id="exercise_fretboard" name="exercise[fretboard]" value={@value} />
      </div>
    </section>
    """
  end

  @doc "The dialogs of the tablature editor (the add choice and the confirmations); the hook fills in the body text."
  def tablature_dialogs(assigns) do
    ~H"""
    <.confirm_dialog
      id="tablature-add-dialog"
      title={gettext("tablature.variations.add_dialog.title")}
      body=""
      close_click="#tablature-add-cancel"
    >
      <:actions>
        <button type="button" id="tablature-add-blank" class="primary-button" autofocus>
          {gettext("tablature.variations.blank")}
        </button>
        <button type="button" id="tablature-add-copy" class="secondary-button">
          {gettext("tablature.variations.copy")}
        </button>
        <button type="button" id="tablature-add-cancel" class="secondary-button">
          {gettext("tablature.dialog.cancel")}
        </button>
      </:actions>
    </.confirm_dialog>

    <.confirm_dialog
      id="tablature-remove-dialog"
      title={gettext("tablature.variations.remove_dialog.title")}
      body=""
      close_click="#tablature-remove-cancel"
    >
      <:actions>
        <button type="button" id="tablature-remove-continue" class="primary-button" autofocus>
          {gettext("tablature.dialog.continue")}
        </button>
        <button type="button" id="tablature-remove-cancel" class="secondary-button">
          {gettext("tablature.dialog.cancel")}
        </button>
      </:actions>
    </.confirm_dialog>

    <.confirm_dialog
      id="tablature-signature-dialog"
      title={gettext("tablature.dialog.signature.title")}
      body=""
      close_click="#tablature-signature-cancel"
    >
      <:actions>
        <button type="button" id="tablature-signature-continue" class="primary-button" autofocus>
          {gettext("tablature.dialog.continue")}
        </button>
        <button type="button" id="tablature-signature-cancel" class="secondary-button">
          {gettext("tablature.dialog.cancel")}
        </button>
      </:actions>
    </.confirm_dialog>

    <.confirm_dialog
      id="tablature-tuning-dialog"
      title={gettext("tablature.dialog.tuning.title")}
      body=""
      close_click="#tablature-tuning-cancel"
    >
      <:actions>
        <button type="button" id="tablature-tuning-continue" class="primary-button" autofocus>
          {gettext("tablature.dialog.continue")}
        </button>
        <button type="button" id="tablature-tuning-cancel" class="secondary-button">
          {gettext("tablature.dialog.cancel")}
        </button>
      </:actions>
    </.confirm_dialog>

    <.confirm_dialog
      id="tablature-clear-dialog"
      title={gettext("tablature.dialog.clear.title")}
      body=""
      close_click="#tablature-clear-cancel"
    >
      <:actions>
        <button type="button" id="tablature-clear-continue" class="primary-button" autofocus>
          {gettext("tablature.dialog.continue")}
        </button>
        <button type="button" id="tablature-clear-cancel" class="secondary-button">
          {gettext("tablature.dialog.cancel")}
        </button>
      </:actions>
    </.confirm_dialog>
    """
  end

  @doc """
  One clip of the draft list (contracts/ui-exercise-editor.md § 4.1). The hidden inputs carry
  the values that Save stores, the loop flag included; the loop chip only flips the draft.
  """
  attr :clip, :map, required: true
  attr :index, :integer, required: true
  attr :read_only, :boolean, default: false

  def clip_row(assigns) do
    assigns = assign(assigns, :display_name, clip_display_name(assigns.clip, assigns.index))

    ~H"""
    <li
      id={"clip-row-#{@clip.key}"}
      class={["clip-row", @read_only && "clip-row--read-only"]}
      data-status={status_name(@clip.status)}
      data-video-id={@read_only && @clip.video_id}
      data-start-seconds={@read_only && @clip.start_seconds}
      data-end-seconds={@read_only && @clip.end_seconds}
      data-loop={@read_only && to_string(@clip.loop)}
    >
      <%= unless @read_only do %>
        <input type="hidden" name={clip_name(@index, :key)} value={@clip.key} />
        <input type="hidden" name={clip_name(@index, :video_id)} value={@clip.video_id} />
        <input
          type="hidden"
          name={clip_name(@index, :start_seconds)}
          value={@clip.start_seconds}
        />
        <input type="hidden" name={clip_name(@index, :end_seconds)} value={@clip.end_seconds} />
        <input type="hidden" name={clip_name(@index, :name)} value={@clip.name} />
        <input type="hidden" name={clip_name(@index, :loop)} value={to_string(@clip.loop)} />
      <% end %>
      <%!-- The thumbnail opens the preview player on demand (#52). --%>
      <button
        type="button"
        id={"clip-preview-open-#{@clip.key}"}
        class="clip-thumb"
        data-preview-key={@clip.key}
        aria-controls="clip-preview"
        aria-expanded="false"
        aria-label={gettext("editor.preview.open", name: @display_name)}
      >
        <img
          src={YouTube.thumbnail_url(@clip.video_id)}
          alt=""
          loading="lazy"
          referrerpolicy="no-referrer"
        />
        <span class="clip-thumb-play" aria-hidden="true">
          <.icon name="hero-play-solid" class="size-5" />
        </span>
      </button>
      <div class="clip-details">
        <p class="clip-name" id={"clip-name-#{@clip.key}"} data-user-data>{@display_name}</p>
        <p class="clip-times">
          <span class="sr-only">{gettext("clip.interval_label")}</span>
          <span id={"clip-interval-#{@clip.key}"} class="clip-interval fm-numeral">
            {clip_interval(@clip)}
          </span>
          <span
            :if={is_integer(@clip.end_seconds)}
            id={"clip-duration-#{@clip.key}"}
            class="clip-duration fm-numeral"
          >
            {gettext("editor.video.length",
              length: ClipTime.duration(@clip.start_seconds || 0, @clip.end_seconds)
            )}
          </span>
        </p>
        <a
          id={"clip-link-#{@clip.key}"}
          class="clip-link"
          href={YouTubeLink.watch_url(@clip.video_id)}
          target="_blank"
          rel="noopener noreferrer"
        >
          <span>{YouTubeLink.display_url(@clip.video_id)}</span>
          <span class="sr-only">{gettext("clip.new_tab_hint")}</span>
        </a>
        <p :if={@clip.status == :unavailable} class="clip-unavailable">
          <.icon name="hero-exclamation-triangle" class="size-5" />
          <span>{gettext("clip.unavailable")}</span>
        </p>
        <a
          :if={@clip.status == :unavailable}
          id={"clip-open-#{@clip.key}"}
          class="secondary-button clip-open"
          href={YouTubeLink.watch_url(@clip.video_id)}
          target="_blank"
          rel="noopener noreferrer"
          aria-describedby={"clip-name-#{@clip.key}"}
        >
          <span>{gettext("clip.open_on_youtube")}</span>
          <span class="sr-only">{gettext("clip.new_tab_hint")}</span>
        </a>
      </div>
      <span :if={@read_only && @clip.loop} id={"clip-loop-#{@clip.key}"} class="material-loop">
        {gettext("material.loop_on")}
      </span>
      <button
        :if={!@read_only}
        type="button"
        id={"clip-loop-#{@clip.key}"}
        class="chip"
        aria-pressed={to_string(@clip.loop)}
        aria-describedby={"clip-name-#{@clip.key}"}
        phx-click="toggle_clip_loop"
        phx-value-key={@clip.key}
      >
        {gettext("editor.video.loop")}
      </button>
      <button
        :if={!@read_only}
        type="button"
        id={"clip-remove-#{@clip.key}"}
        class="icon-button-circular-outline clip-remove"
        phx-click="remove_clip"
        phx-value-key={@clip.key}
        aria-label={gettext("editor.video.remove", name: @display_name)}
      >
        <.icon name="hero-x-mark" class="size-5" />
      </button>
    </li>
    """
  end

  @doc """
  The "Videos" section of the editor: the draft list and the add-clip fields. The fields
  belong to `#clip-form` (outside the exercise form) through the `form` attribute.
  """
  attr :clips, :list, required: true
  attr :clip_form, Phoenix.HTML.Form, required: true
  attr :announcement, :any, default: nil
  attr :alert, :string, default: nil
  attr :max, :any, required: true, doc: "the account's clip limit, an integer or `:unlimited`"

  attr :locked_tools, :string,
    default: "[]",
    doc: "the JSON list of the Pro tools the account lacks (feature 069), `\"[]\"` on Pro"

  def clip_section(assigns) do
    ~H"""
    <section id="clips-section" class="clips-section card" aria-labelledby="clips-heading">
      <h2 id="clips-heading">{gettext("editor.video.title")}</h2>
      <p id="clips-description" class="section-description">
        {gettext("editor.video.description")}
      </p>
      <ol :if={@clips != []} id="clip-list" class="clip-list">
        <.clip_row :for={{clip, index} <- Enum.with_index(@clips)} clip={clip} index={index} />
      </ol>
      <p :if={@clips == []} id="clips-empty" class="muted">{gettext("clip.empty")}</p>
      <div
        id="clip-preview"
        class="clip-preview"
        phx-hook="ClipPreview"
        phx-update="ignore"
        data-locked-tools={@locked_tools}
        hidden
      >
      </div>

      <fieldset id="clip-fields" class="clip-fields">
        <legend class="field-label">{gettext("clip.form.legend")}</legend>
        <.clip_field
          form={@clip_form}
          field={:url}
          label={gettext("clip.field.url")}
          hint={gettext("clip.field.url_hint")}
          autocomplete="off"
          inputmode="url"
          placeholder={gettext("clip.field.url_placeholder")}
          class="clip-field-url"
        />
        <.clip_field
          form={@clip_form}
          field={:start}
          label={gettext("clip.field.start")}
          autocomplete="off"
          inputmode="numeric"
          placeholder={gettext("clip.field.time_placeholder")}
          class="clip-field-time"
        />
        <.clip_field
          form={@clip_form}
          field={:end}
          label={gettext("clip.field.end")}
          autocomplete="off"
          inputmode="numeric"
          placeholder={gettext("media.field.end_placeholder")}
          class="clip-field-time"
        />
        <.clip_field
          form={@clip_form}
          field={:name}
          label={gettext("clip.field.name")}
          autocomplete="off"
          placeholder={gettext("editor.video.name_placeholder")}
          class="clip-field-name"
        />
        <button
          type="submit"
          form="clip-form"
          id="add-clip"
          class="secondary-button"
          disabled={Entitlements.at_limit?(length(@clips), @max)}
        >
          {gettext("clip.add")}
        </button>
        <p id="clip_url_hint" class="field-hint">{gettext("clip.field.url_hint")}</p>
        <.limit_notice
          :if={Entitlements.at_limit?(length(@clips), @max)}
          id="clips-limit-notice"
          kind={:clips}
          limit={@max}
          count={length(@clips)}
        />
      </fieldset>

      <div id="clip-alert" role="alert" class="sr-only">{@alert}</div>
      <div id="clip-status" role="status" class="exercise-status">
        <p :if={@announcement == :added} class="inline-confirmation">{gettext("clip.added")}</p>
        <p :if={match?({:removed, _}, @announcement)}>
          {gettext("clip.removed", name: elem(@announcement, 1))}
        </p>
      </div>
      <template id="clip-offline-message">{gettext("clip.offline")}</template>
    </section>
    """
  end

  attr :form, Phoenix.HTML.Form, required: true
  attr :field, :atom, required: true
  attr :label, :string, required: true
  attr :hint, :string, default: nil
  attr :class, :string, default: nil
  attr :prefix, :string, default: "clip"
  attr :rest, :global, include: ~w(autocomplete inputmode placeholder)

  defp clip_field(assigns) do
    id = "#{assigns.prefix}_#{assigns.field}"
    errors = Keyword.get_values(assigns.form.errors, assigns.field)

    assigns =
      assign(assigns,
        id: id,
        value: assigns.form.params[to_string(assigns.field)] || "",
        error: List.first(errors),
        describedby:
          [assigns.hint && "#{id}_hint", errors != [] && "#{id}_error"]
          |> Enum.filter(& &1)
          |> Enum.join(" ")
      )

    ~H"""
    <div class={["field", @class]}>
      <label for={@id} class="field-label">{@label}</label>
      <input
        type="text"
        id={@id}
        name={"#{@prefix}[#{@field}]"}
        form={"#{@prefix}-form"}
        value={@value}
        aria-invalid={@error && "true"}
        aria-describedby={if @describedby == "", do: nil, else: @describedby}
        {@rest}
      />
      <p :if={@error} id={"#{@id}_error"} class="field-error">{translate_error(@error)}</p>
    </div>
    """
  end

  @doc """
  One audio item of the editor list with its hidden `exercise[audio_items][i][…]` inputs.
  """
  attr :item, :map, required: true
  attr :index, :integer, required: true
  attr :read_only, :boolean, default: false

  def audio_row(assigns) do
    ~H"""
    <li
      id={"audio-row-#{@item.key}"}
      class={["audio-row", @read_only && "audio-row--read-only"]}
      data-url={@read_only && @item.url}
      data-start-seconds={@read_only && @item.start_seconds}
      data-end-seconds={@read_only && @item.end_seconds}
      data-name={@read_only && @item.name}
      data-kind={@read_only && @item.kind}
      data-loop={@read_only && to_string(@item.loop)}
    >
      <%= unless @read_only do %>
        <input type="hidden" name={audio_name(@index, :key)} value={@item.key} />
        <input type="hidden" name={audio_name(@index, :url)} value={@item.url} />
        <input
          type="hidden"
          name={audio_name(@index, :start_seconds)}
          value={@item.start_seconds}
        />
        <input type="hidden" name={audio_name(@index, :end_seconds)} value={@item.end_seconds} />
        <input type="hidden" name={audio_name(@index, :name)} value={@item.name} />
        <input type="hidden" name={audio_name(@index, :kind)} value={@item.kind} />
        <input type="hidden" name={audio_name(@index, :loop)} value={to_string(@item.loop)} />
      <% end %>
      <%!-- Plays the draft values in the preview player above the list (#70). --%>
      <button
        type="button"
        id={"audio-preview-open-#{@item.key}"}
        class="icon-button-circular-outline audio-preview-open"
        data-audio-preview-key={@item.key}
        aria-controls="audio-preview"
        aria-expanded="false"
        aria-label={gettext("audio.preview.open", name: audio_display_name(@item))}
      >
        <.icon name="hero-play-solid" class="size-5" />
      </button>
      <div class="audio-details">
        <p class="audio-name" id={"audio-name-#{@item.key}"} data-user-data>
          {audio_display_name(@item)}
        </p>
        <p class="audio-meta">
          <span class="sr-only">{gettext("audio.source_label")}</span>
          <span id={"audio-source-#{@item.key}"} class="audio-source" data-user-data>
            {AudioLink.domain(@item.url)}
          </span>
          <span class="sr-only">{gettext("audio.interval_label")}</span>
          <span id={"audio-interval-#{@item.key}"} class="audio-interval fm-numeral">
            {audio_interval(@item)}
          </span>
        </p>
      </div>
      <span :if={@read_only} id={"audio-kind-#{@item.key}"} class="material-kind">
        {audio_kind_label(@item.kind)}
      </span>
      <span :if={@read_only && @item.loop} id={"audio-loop-#{@item.key}"} class="material-loop">
        {gettext("material.loop_on")}
      </span>
      <button
        :if={!@read_only}
        type="button"
        id={"audio-kind-#{@item.key}"}
        class="chip"
        aria-describedby={"audio-name-#{@item.key}"}
        phx-click="toggle_audio_kind"
        phx-value-key={@item.key}
      >
        {audio_kind_label(@item.kind)}
      </button>
      <button
        :if={!@read_only}
        type="button"
        id={"audio-loop-#{@item.key}"}
        class="chip"
        aria-pressed={to_string(@item.loop)}
        aria-describedby={"audio-name-#{@item.key}"}
        phx-click="toggle_audio_loop"
        phx-value-key={@item.key}
      >
        {gettext("audio.loop")}
      </button>
      <button
        :if={!@read_only}
        type="button"
        id={"audio-remove-#{@item.key}"}
        class="icon-button-circular-outline audio-remove"
        phx-click="remove_audio"
        phx-value-key={@item.key}
        aria-label={gettext("audio.remove", name: audio_display_name(@item))}
      >
        <.icon name="hero-x-mark" class="size-5" />
      </button>
    </li>
    """
  end

  @doc """
  The "Audio" section of the editor: the draft list and the add-audio fields. The fields
  belong to `#audio-form` (outside the exercise form) through the `form` attribute.
  """
  attr :items, :list, required: true
  attr :audio_form, Phoenix.HTML.Form, required: true
  attr :announcement, :any, default: nil
  attr :alert, :string, default: nil

  attr :max, :any,
    required: true,
    doc: "the account's audio-link limit, an integer or `:unlimited`"

  attr :locked_tools, :string,
    default: "[]",
    doc: "the JSON list of the Pro tools the account lacks (feature 069), `\"[]\"` on Pro"

  def audio_section(assigns) do
    # On Free the limit is 0 audio links, but "Add" stays pressable: the device explains the Pro
    # part instead of the add form (069, R-08), and the server still refuses a hand-made add.
    assigns =
      assign(
        assigns,
        :add_locked?,
        "add_backing_audio" in locked_tool_names(assigns.locked_tools)
      )

    ~H"""
    <section id="audio-section" class="audio-section card" aria-labelledby="audio-heading">
      <h2 id="audio-heading">{gettext("audio.heading")}</h2>
      <p id="audio-description" class="section-description">{gettext("audio.description")}</p>
      <ol
        :if={@items != []}
        id="audio-list"
        class="audio-list"
        data-locked-tools={@locked_tools}
        data-pro-row
      >
        <.audio_row :for={{item, index} <- Enum.with_index(@items)} item={item} index={index} />
      </ol>
      <p :if={@items == []} id="audio-empty" class="muted">{gettext("audio.empty")}</p>
      <div
        id="audio-preview"
        class="audio-preview"
        phx-hook="AudioPreview"
        phx-update="ignore"
        data-locked-tools={@locked_tools}
        hidden
      >
      </div>

      <fieldset id="audio-fields" class="audio-fields" data-pro-row>
        <legend class="field-label">{gettext("audio.form.legend")}</legend>
        <.clip_field
          prefix="audio"
          form={@audio_form}
          field={:url}
          label={gettext("audio.field.url")}
          hint={gettext("audio.field.url_hint")}
          autocomplete="off"
          inputmode="url"
          placeholder={gettext("audio.field.url_placeholder")}
          class="audio-field-url"
        />
        <.clip_field
          prefix="audio"
          form={@audio_form}
          field={:start}
          label={gettext("audio.field.start")}
          autocomplete="off"
          inputmode="numeric"
          placeholder={gettext("clip.field.time_placeholder")}
          class="audio-field-time"
        />
        <.clip_field
          prefix="audio"
          form={@audio_form}
          field={:end}
          label={gettext("audio.field.end")}
          autocomplete="off"
          inputmode="numeric"
          placeholder={gettext("media.field.end_placeholder")}
          class="audio-field-time"
        />
        <.clip_field
          prefix="audio"
          form={@audio_form}
          field={:name}
          label={gettext("audio.field.name")}
          autocomplete="off"
          placeholder={gettext("audio.field.name_placeholder")}
          class="audio-field-name"
        />
        <button
          type="submit"
          form="audio-form"
          id="add-audio"
          class="secondary-button"
          disabled={Entitlements.at_limit?(length(@items), @max) and not @add_locked?}
        >
          {gettext("audio.add")}
        </button>
        <p id="audio_url_hint" class="field-hint">{gettext("audio.field.url_hint")}</p>
        <p
          :if={Entitlements.at_limit?(length(@items), @max) and not @add_locked?}
          id="audio-limit"
          role="note"
          class="muted"
        >
          {ngettext("audio.limit_reached", "audio.limit_reached.other", @max, count: @max)}
        </p>
      </fieldset>

      <div id="audio-alert" role="alert" class="sr-only">{@alert}</div>
      <div id="audio-status" role="status" class="exercise-status">
        <p :if={@announcement == :added} class="inline-confirmation">{gettext("audio.added")}</p>
        <p :if={match?({:removed, _}, @announcement)}>
          {gettext("audio.removed", name: elem(@announcement, 1))}
        </p>
        <p :if={match?({:kind, _}, @announcement)}>
          {gettext("audio.kind_changed", type: audio_kind_label(elem(@announcement, 1)))}
        </p>
      </div>
    </section>
    """
  end

  defp locked_tool_names(json) do
    case Jason.decode(json) do
      {:ok, names} when is_list(names) -> names
      _ -> []
    end
  end

  @doc "The name of an audio item, or its source domain when it has none."
  def audio_display_name(%{name: name}) when is_binary(name) and name != "", do: name
  def audio_display_name(%{url: url}), do: AudioLink.domain(url)

  @doc """
  The name of a clip: its own, else the video title, else "Clip n" with `n` its place in the
  list (`index` counts from 0).
  """
  def clip_display_name(%{name: name}, _index) when is_binary(name) and name != "", do: name

  def clip_display_name(%{title: title}, _index) when is_binary(title) and title != "",
    do: title

  def clip_display_name(_clip, index), do: gettext("clip.default_name", n: index + 1)

  @doc "The interval wording of an audio item."
  def audio_interval(item), do: media_interval(item, gettext("audio.interval.whole"))

  @doc "The interval wording of a clip; same rules as an audio item."
  def clip_interval(clip), do: media_interval(clip, gettext("clip.interval.whole"))

  # Start and end are optional on both media (#70): the wording says which bounds are set.
  defp media_interval(%{start_seconds: nil, end_seconds: nil}, whole), do: whole

  defp media_interval(%{start_seconds: start, end_seconds: nil}, _whole),
    do: gettext("audio.interval.from", start: ClipTime.format(start))

  defp media_interval(%{start_seconds: nil, end_seconds: finish}, _whole),
    do: gettext("audio.interval.until", end: ClipTime.format(finish))

  defp media_interval(%{start_seconds: start, end_seconds: finish}, _whole),
    do:
      gettext("audio.interval.range", start: ClipTime.format(start), end: ClipTime.format(finish))

  @doc "The visible name of an audio kind."
  def audio_kind_label(:reference), do: gettext("audio.kind.reference")
  def audio_kind_label(_kind), do: gettext("audio.kind.backing")

  defp audio_name(index, key), do: "exercise[audio_items][#{index}][#{key}]"

  defp clip_name(index, key), do: "exercise[clips][#{index}][#{key}]"

  defp status_name(:pending), do: "unknown"
  defp status_name(status), do: Atom.to_string(status)
end
