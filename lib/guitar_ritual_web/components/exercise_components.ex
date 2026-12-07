defmodule GuitarRitualWeb.ExerciseComponents do
  @moduledoc """
  Components shared by the exercise list and editor (contracts/ui-screens.md).
  """
  use Phoenix.Component
  use Gettext, backend: GuitarRitualWeb.Gettext

  alias GuitarRitual.Exercises.Category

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
  The live summary of the exercise being edited. Its content is written by the
  `ExerciseEditor` hook, so the panel is `phx-update="ignore"`; the formatting
  templates and category labels come from `data-*` attributes.
  """
  attr :id, :string, default: "exercise-summary"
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
      <p id="summary-duration">{gettext("exercise.duration_minutes", count: @duration)}</p>
      <p id="summary-tempo">
        {gettext("exercise.tempo_range", start: @start_bpm, target: @target_bpm)}
      </p>
      <p id="summary-material">{gettext("exercise.material.instructions_only")}</p>
    </aside>
    """
  end

  @doc """
  A confirmation dialog on a native `<dialog>`. It is opened by script (`showModal()`);
  `Esc` closes it.
  """
  attr :id, :string, required: true
  attr :title, :string, required: true
  attr :body, :string, required: true
  slot :actions, required: true

  def confirm_dialog(assigns) do
    ~H"""
    <dialog
      id={@id}
      class="confirm-dialog"
      aria-labelledby={"#{@id}-title"}
      aria-describedby={"#{@id}-body"}
    >
      <h2 id={"#{@id}-title"}>{@title}</h2>
      <p id={"#{@id}-body"}>{@body}</p>
      <div class="confirm-dialog-actions">
        {render_slot(@actions)}
      </div>
    </dialog>
    """
  end
end
