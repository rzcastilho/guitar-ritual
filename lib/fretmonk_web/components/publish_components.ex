defmodule FretmonkWeb.PublishComponents do
  @moduledoc """
  The two steps of the publish page (contracts/ui.md § 3): the form and the exact preview.
  Everything the owner typed or the plan holds is untrusted text and is only ever rendered
  through HEEx escaping, marked `data-user-data`.
  """
  use FretmonkWeb, :html

  import FretmonkWeb.GalleryComponents,
    only: [exercise_list: 1, load: 2, plan_tags: 1, week_card: 1]

  import FretmonkWeb.ShellComponents, only: [back_link: 1, page_header: 1]
  import FretmonkWeb.StateComponents, only: [notice: 1]

  alias Fretmonk.Gallery.{Level, Topic}

  attr :plan, :map, required: true
  attr :step, :atom, values: [:form, :preview], required: true
  attr :action, :atom, values: [:new, :update], default: :new
  slot :inner_block, required: true

  @doc "The page header shared by both steps."
  def publish_page(assigns) do
    ~H"""
    <div id="publish-page" class="publish-page">
      <.page_header id="publish-header">
        <:back>
          <.back_link id="publish-back-to-plan" navigate={~p"/plan/#{@plan.id}"}>
            {gettext("publish.back_to_plan")}
          </.back_link>
        </:back>
        <:title>
          <h1 id="publish-heading" data-user-data>
            <%= if @action == :update do %>
              {gettext("publish.update.heading", name: @plan.name)}
            <% else %>
              {gettext("publish.heading", name: @plan.name)}
            <% end %>
          </h1>
        </:title>
        <:subtitle>
          <p id="publish-intro">{gettext("publish.intro")}</p>
        </:subtitle>
      </.page_header>
      {render_slot(@inner_block)}
    </div>
    """
  end

  attr :form, Phoenix.HTML.Form, required: true
  attr :cancel_href, :string, required: true

  @doc "Step `:form`: title, description, level and topics, what is public and what is not."
  def publish_form(assigns) do
    ~H"""
    <div class="card publish-card">
      <.form
        for={@form}
        id="publish-form"
        class="publish-form exercise-form"
        phx-change="validate"
        phx-submit="preview"
      >
        <.text_field
          id="publish-title"
          field={@form[:title]}
          label={gettext("publish.field.title")}
          maxlength="100"
        />

        <.text_field
          id="publish-description"
          field={@form[:description]}
          label={gettext("publish.field.description")}
          hint={gettext("publish.field.description_hint")}
          type="textarea"
        />

        <fieldset
          id="publish-level"
          class="field gallery-chip-group"
          aria-describedby={error_id(@form[:level])}
        >
          <legend class="field-label">{gettext("publish.field.level")}</legend>
          <div class="gallery-chips">
            <label :for={value <- Level.values()} class="chip">
              <input
                type="radio"
                id={"publish-level-#{value}"}
                name={@form[:level].name}
                value={value}
                checked={@form[:level].value == value}
              />
              {Level.label(value)}
            </label>
          </div>
          <.field_error id={error_id(@form[:level])} field={@form[:level]} />
        </fieldset>

        <fieldset
          id="publish-topics"
          class="field gallery-chip-group"
          aria-describedby={error_id(@form[:topics])}
        >
          <legend class="field-label">{gettext("publish.field.topics")}</legend>
          <input type="hidden" name={"#{@form[:topics].name}[]"} value="" />
          <div class="gallery-chips">
            <label :for={value <- Topic.values()} class="chip">
              <input
                type="checkbox"
                id={"publish-topic-#{value}"}
                name={"#{@form[:topics].name}[]"}
                value={value}
                checked={value in List.wrap(@form[:topics].value)}
              />
              {Topic.label(value)}
            </label>
          </div>
          <.field_error id={error_id(@form[:topics])} field={@form[:topics]} />
        </fieldset>

        <div class="publish-wells">
          <section id="publish-public" class="well" aria-labelledby="publish-public-heading">
            <h2 id="publish-public-heading">{gettext("publish.public.title")}</h2>
            <ul>
              <li>{gettext("publish.public.week")}</li>
              <li>{gettext("publish.public.exercises")}</li>
              <li>{gettext("publish.public.links")}</li>
              <li>{gettext("publish.public.name")}</li>
            </ul>
          </section>
          <section id="publish-private" class="well" aria-labelledby="publish-private-heading">
            <h2 id="publish-private-heading">{gettext("publish.private.title")}</h2>
            <ul>
              <li>{gettext("publish.private.notes")}</li>
              <li>{gettext("publish.private.history")}</li>
              <li>{gettext("publish.private.recordings")}</li>
              <li>{gettext("publish.private.email")}</li>
            </ul>
          </section>
        </div>

        <p id="publish-terms" class="publish-terms">
          {gettext("publish.terms")}
          <a id="publish-terms-link" href="/terms" class="text-link">{gettext("publish.terms_link")}</a>
        </p>

        <div class="publish-actions">
          <.link id="publish-cancel" navigate={@cancel_href} class="outline-button action-link">
            {gettext("publish.cancel")}
          </.link>
          <button id="publish-continue" type="submit" class="secondary-button">
            {gettext("publish.continue")}
          </button>
        </div>
      </.form>
    </div>
    """
  end

  attr :preview, :map, required: true
  attr :error, :string, default: nil
  attr :error_href, :string, default: nil
  attr :changed?, :boolean, default: false
  attr :action, :atom, values: [:new, :update], default: :new
  attr :makes_public?, :boolean, default: false

  @doc """
  Step `:preview`: exactly what will be published. The confirm event carries the digest the
  owner is looking at.
  """
  def publish_preview(assigns) do
    %{form: form, detail: detail} = assigns.preview

    assigns =
      assign(assigns,
        plan: %{blocks: detail.blocks, exercises: detail.exercises, totals: detail.totals},
        form_values: form
      )

    ~H"""
    <div id="publish-preview" class="publish-preview">
      <p :if={@changed?} id="publish-changed" role="status" class="notice">
        <span class="notice-body">{gettext("publish.changed")}</span>
      </p>

      <header class="publish-preview-header">
        <h2 id="publish-preview-title" data-user-data>{@form_values.title}</h2>
        <p id="publish-preview-author" data-user-data>
          {gettext("gallery.author.by", name: @preview.author_name)}
        </p>
        <p id="publish-preview-load" class="fm-numeral">
          {load(@preview.detail.study_days, @preview.detail.weekly_minutes)}
        </p>
        <.plan_tags
          id="publish-preview-topics"
          level={@form_values.level}
          topics={@form_values.topics}
        />
        <p id="publish-preview-description" data-user-data phx-no-format>{@form_values.description}</p>
      </header>

      <.week_card plan={@plan} />
      <.exercise_list plan={@plan} />

      <.notice id="publish-public-notice" kind={:neutral} role="status">
        {gettext("publish.public_notice")}
      </.notice>

      <.notice
        :if={@action == :update and @makes_public?}
        id="publish-update-makes-public"
        kind={:neutral}
        role="status"
      >
        {gettext("publish.update.makes_public")}
      </.notice>

      <p id="publish-not-published" class="publish-not-published">
        {gettext("publish.not_published")}
      </p>

      <p :if={@action == :update} id="publish-update-note" class="publish-not-published">
        {gettext("publish.update.note")}
      </p>

      <p :if={@error} id="publish-error" role="alert" class="field-error">
        {@error}
        <.link :if={@error_href} id="publish-error-link" navigate={@error_href} class="text-link">
          {if @action == :update,
            do: gettext("publish.back_to_plan"),
            else: gettext("publish.view_publication")}
        </.link>
      </p>

      <div class="publish-actions">
        <button id="publish-back" type="button" class="outline-button" phx-click="back">
          {gettext("publish.back_to_edit")}
        </button>
        <button
          id="publish-confirm"
          type="button"
          class="primary-button"
          phx-click="confirm"
          phx-value-digest={@preview.digest}
          phx-disable-with={gettext("publish.confirming")}
        >
          {if @action == :update,
            do: gettext("publish.update.confirm"),
            else: gettext("publish.confirm")}
        </button>
      </div>
    </div>
    """
  end

  attr :id, :string, required: true
  attr :field, Phoenix.HTML.FormField, required: true
  attr :label, :string, required: true
  attr :hint, :string, default: nil
  attr :type, :string, default: "text"
  attr :rest, :global, include: ~w(maxlength)

  defp text_field(assigns) do
    assigns = assign(assigns, :error, List.first(assigns.field.errors))

    ~H"""
    <div class="field">
      <label for={@id} class="field-label">{@label}</label>
      <textarea
        :if={@type == "textarea"}
        id={@id}
        name={@field.name}
        rows="5"
        aria-invalid={@error && "true"}
        aria-describedby={describedby(@id, @hint, @error)}
        data-user-data
        {@rest}
      >{Phoenix.HTML.Form.normalize_value("textarea", @field.value)}</textarea>
      <input
        :if={@type != "textarea"}
        type="text"
        id={@id}
        name={@field.name}
        value={@field.value}
        aria-invalid={@error && "true"}
        aria-describedby={describedby(@id, @hint, @error)}
        data-user-data
        {@rest}
      />
      <p :if={@hint} id={"#{@id}_hint"} class="field-hint">{@hint}</p>
      <p :if={@error} id={"#{@id}_error"} class="field-error">{error_text(@error)}</p>
    </div>
    """
  end

  attr :id, :string, required: true
  attr :field, Phoenix.HTML.FormField, required: true

  defp field_error(assigns) do
    ~H"""
    <p :if={@field.errors != []} id={@id} class="field-error">
      {error_text(List.first(@field.errors))}
    </p>
    """
  end

  defp describedby(id, hint, error) do
    case Enum.reject([hint && "#{id}_hint", error && "#{id}_error"], &is_nil/1) do
      [] -> nil
      ids -> Enum.join(ids, " ")
    end
  end

  defp error_id(%Phoenix.HTML.FormField{id: id, errors: [_ | _]}), do: "#{id}_error"
  defp error_id(_field), do: nil

  # Changeset error keys are message ids of the default domain (`PublishCatalog`).
  defp error_text({message, opts}),
    do: Gettext.dgettext(FretmonkWeb.Gettext, "default", message, opts)
end
