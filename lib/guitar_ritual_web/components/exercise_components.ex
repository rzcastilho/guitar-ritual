defmodule GuitarRitualWeb.ExerciseComponents do
  @moduledoc """
  Components shared by the exercise list and editor (contracts/ui-screens.md).
  """
  use Phoenix.Component
  use Gettext, backend: GuitarRitualWeb.Gettext

  import GuitarRitualWeb.CoreComponents, only: [icon: 1, translate_error: 1]

  alias GuitarRitual.Exercises.{Category, ClipTime, YouTubeLink}
  alias GuitarRitual.YouTube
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

  defp origin_label(:template), do: gettext("exercise.origin.template")
  defp origin_label(:own), do: gettext("exercise.origin.own")

  @doc """
  The read-only view of a team template (contracts/ui-library.md § 2). Instructions are shown
  as escaped plain text with their line breaks; there is no form, Save, Delete or clip list.
  """
  attr :template, :map, required: true
  attr :customize_path, :string, required: true
  attr :back_path, :string, required: true

  def template_view(assigns) do
    ~H"""
    <section id="template-view" class="template-view" aria-labelledby="template-name">
      <p><.origin_badge origin={:template} id="template-origin" /></p>
      <h1 id="template-name" data-user-data>{@template.name}</h1>
      <p id="template-category"><.category_badge category={@template.category} /></p>
      <p id="template-duration" class="gr-numeral">
        {gettext("exercise.duration_minutes", count: @template.default_duration_minutes)}
      </p>
      <p id="template-tempos" class="gr-numeral">
        {gettext("exercise.tempo_range",
          start: @template.default_start_bpm,
          target: @template.default_target_bpm
        )}
      </p>
      <h2 id="template-instructions-heading">{gettext("exercise.template.instructions_heading")}</h2>
      <p
        id="template-instructions"
        class="whitespace-pre-line"
        data-user-data
        aria-labelledby="template-instructions-heading"
      >
        <%= if String.trim(@template.instructions || "") == "" do %>
          {gettext("exercise.template.no_instructions")}
        <% else %>
          {@template.instructions}
        <% end %>
      </p>
      <div class="template-actions flex flex-wrap gap-3">
        <.link
          id="template-customize"
          navigate={@customize_path}
          class="inline-flex min-h-11 items-center rounded-lg px-4 font-semibold"
          aria-label={gettext("exercise.template.customize_named", name: @template.name)}
        >
          {gettext("exercise.template.customize")}
        </.link>
        <.link
          id="template-back"
          navigate={@back_path}
          class="inline-flex min-h-11 items-center px-4"
        >
          {gettext("exercise.template.back")}
        </.link>
      </div>
    </section>
    """
  end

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
      <a id={@new_id} href={@new_path} class="primary-button action-link">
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
  attr :clip_count, :integer, default: 0
  attr :category, :atom, required: true
  attr :name, :string, default: ""
  attr :duration, :integer, required: true
  attr :start_bpm, :integer, required: true
  attr :target_bpm, :integer, required: true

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
      class="exercise-summary"
      data-categories={Jason.encode!(@categories)}
      data-untitled={gettext("exercise.summary.untitled")}
      data-material-counts={Jason.encode!(material_counts())}
      data-duration-template={gettext("exercise.duration_minutes", count: "{count}")}
      data-tempo-template={gettext("exercise.tempo_range", start: "{start}", target: "{target}")}
    >
      <h2 id="exercise-summary-heading">{gettext("exercise.summary.heading")}</h2>
      <p id="summary-category">
        <.category_badge category={@category} />
      </p>
      <p id="summary-name" data-user-data>
        {if String.trim(@name) == "", do: gettext("exercise.summary.untitled"), else: @name}
      </p>
      <p id="summary-duration" class="gr-numeral">
        {gettext("exercise.duration_minutes", count: @duration)}
      </p>
      <p id="summary-tempo" class="gr-numeral">
        {gettext("exercise.tempo_range", start: @start_bpm, target: @target_bpm)}
      </p>
      <p id="summary-material">{material_text(@clip_count)}</p>
    </aside>
    """
  end

  @doc "The material line of an exercise: its video count, or \"Instructions only\"."
  def material_text(count) when is_integer(count) and count > 0,
    do:
      ngettext("exercise.material.videos.one", "exercise.material.videos.other", count,
        count: count
      )

  def material_text(_count), do: gettext("exercise.material.instructions_only")

  # Pre-pluralised strings for 0..20 clips, so the hook needs no plural rules (R-12).
  defp material_counts, do: Map.new(0..20, &{Integer.to_string(&1), material_text(&1)})

  @doc """
  A confirmation dialog on a native `<dialog>`. It is opened by script (`showModal()`);
  `Esc` closes it.
  """
  attr :id, :string, required: true
  attr :title, :string, required: true
  attr :body, :string, required: true
  slot :extra
  slot :actions, required: true

  def confirm_dialog(assigns) do
    ~H"""
    <dialog
      id={@id}
      class="confirm-dialog"
      phx-mounted={JS.ignore_attributes(["open"])}
      aria-labelledby={"#{@id}-title"}
      aria-describedby={"#{@id}-body"}
    >
      <h2 id={"#{@id}-title"}>{@title}</h2>
      <p id={"#{@id}-body"}>{@body} {render_slot(@extra)}</p>
      <div class="confirm-dialog-actions">
        {render_slot(@actions)}
      </div>
    </dialog>
    """
  end

  @doc """
  One clip of the draft list (contracts/ui-clips.md § 1). The hidden inputs carry the
  values that Save stores; the typed link, title and availability are display only.
  """
  attr :clip, :map, required: true
  attr :index, :integer, required: true

  def clip_row(assigns) do
    ~H"""
    <li
      id={"clip-row-#{@clip.key}"}
      class="clip-row"
      data-status={status_name(@clip.status)}
    >
      <input type="hidden" name={clip_name(@index, :key)} value={@clip.key} />
      <input type="hidden" name={clip_name(@index, :video_id)} value={@clip.video_id} />
      <input type="hidden" name={clip_name(@index, :start_seconds)} value={@clip.start_seconds} />
      <input type="hidden" name={clip_name(@index, :end_seconds)} value={@clip.end_seconds} />
      <input type="hidden" name={clip_name(@index, :name)} value={@clip.name} />
      <img
        :if={@clip.status == :available}
        class="clip-thumb"
        src={YouTube.thumbnail_url(@clip.video_id)}
        alt=""
        loading="lazy"
        referrerpolicy="no-referrer"
      />
      <span
        :if={@clip.status != :available}
        class="clip-thumb clip-thumb-placeholder"
        aria-hidden="true"
      ></span>
      <div class="clip-details">
        <p class="clip-name" id={"clip-name-#{@clip.key}"} data-user-data>{@clip.name}</p>
        <p :if={@clip.status == :available and @clip.title} class="clip-title" data-user-data>
          {@clip.title}
        </p>
        <p class="clip-times">
          <span class="sr-only">{gettext("clip.interval_label")}</span>
          <span class="clip-interval gr-numeral">{ClipTime.interval(
            @clip.start_seconds,
            @clip.end_seconds
          )}</span>
          <span class="sr-only">{gettext("clip.duration_label")}</span>
          <span class="clip-duration gr-numeral">{ClipTime.duration(
            @clip.start_seconds,
            @clip.end_seconds
          )}</span>
        </p>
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
        <label class="clip-loop" for={"clip-loop-#{@clip.key}"}>
          <input type="hidden" name={clip_name(@index, :loop)} value="false" />
          <input
            type="checkbox"
            class="clip-loop-input"
            id={"clip-loop-#{@clip.key}"}
            name={clip_name(@index, :loop)}
            value="true"
            checked={@clip.loop}
            aria-describedby={"clip-name-#{@clip.key}"}
          />
          <span class="clip-loop-switch" aria-hidden="true"></span>
          <span>{gettext("clip.loop")}</span>
        </label>
        <button
          type="button"
          id={"clip-preview-#{@clip.key}"}
          class="secondary-button clip-preview-button"
          data-clip-preview={@clip.key}
          aria-label={gettext("clip.preview_named", name: @clip.name)}
        >
          {gettext("clip.preview")}
        </button>
        <button
          type="button"
          id={"clip-remove-#{@clip.key}"}
          class="secondary-button clip-remove"
          phx-click="remove_clip"
          phx-value-key={@clip.key}
          aria-label={gettext("clip.remove_named", name: @clip.name)}
        >
          {gettext("clip.remove")}
        </button>
      </div>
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

  def clip_section(assigns) do
    ~H"""
    <section id="clips-section" class="clips-section" aria-labelledby="clips-heading">
      <h2 id="clips-heading">{gettext("clip.section.heading")}</h2>
      <ol :if={@clips != []} id="clip-list" class="clip-list">
        <.clip_row :for={{clip, index} <- Enum.with_index(@clips)} clip={clip} index={index} />
      </ol>
      <p :if={@clips == []} id="clips-empty" class="muted">{gettext("clip.empty")}</p>
      <div id="clip-preview" class="clip-preview" phx-hook="ClipPreview" phx-update="ignore" hidden>
      </div>

      <fieldset id="clip-fields" class="clip-fields">
        <legend>{gettext("clip.form.legend")}</legend>
        <.clip_field
          form={@clip_form}
          field={:url}
          label={gettext("clip.field.url")}
          hint={gettext("clip.field.url_hint")}
          autocomplete="off"
          inputmode="url"
        />
        <.clip_field
          form={@clip_form}
          field={:start}
          label={gettext("clip.field.start")}
          hint={gettext("clip.field.time_hint")}
          autocomplete="off"
        />
        <.clip_field
          form={@clip_form}
          field={:end}
          label={gettext("clip.field.end")}
          autocomplete="off"
        />
        <.clip_field
          form={@clip_form}
          field={:name}
          label={gettext("clip.field.name")}
          hint={gettext("clip.field.name_hint")}
          autocomplete="off"
        />
        <p :if={length(@clips) >= 20} id="clip-limit" role="note" class="muted">
          {gettext("clip.limit_reached")}
        </p>
        <button
          type="submit"
          form="clip-form"
          id="add-clip"
          class="primary-button"
          disabled={length(@clips) >= 20}
        >
          {gettext("clip.add")}
        </button>
      </fieldset>

      <div id="clip-alert" role="alert" class="exercise-alert"></div>
      <div id="clip-status" role="status" class="exercise-status">
        <p :if={@announcement == :added}>{gettext("clip.added")}</p>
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
  attr :rest, :global, include: ~w(autocomplete inputmode)

  defp clip_field(assigns) do
    id = "clip_#{assigns.field}"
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
    <div class="field">
      <label for={@id}>{@label}</label>
      <p :if={@hint} id={"#{@id}_hint"} class="muted">{@hint}</p>
      <input
        type="text"
        id={@id}
        name={"clip[#{@field}]"}
        form="clip-form"
        value={@value}
        aria-invalid={@error && "true"}
        aria-describedby={if @describedby == "", do: nil, else: @describedby}
        {@rest}
      />
      <p :if={@error} id={"#{@id}_error"} class="field-error">{translate_error(@error)}</p>
    </div>
    """
  end

  defp clip_name(index, key), do: "exercise[clips][#{index}][#{key}]"

  defp status_name(:pending), do: "unknown"
  defp status_name(status), do: Atom.to_string(status)
end
