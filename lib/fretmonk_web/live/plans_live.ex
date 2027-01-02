defmodule FretmonkWeb.PlansLive do
  @moduledoc """
  "Meus planos": every plan of the user with its summary and the management actions
  (open, activate, deactivate, duplicate, rename, delete), plus "Novo plano" (contracts/ui-contract.md § 5).

  Plans are streamed; the count and the active flag are their own assigns because streams
  cannot be counted. Every action re-streams the rows so the stream items see the new state.
  Plan names are user data and render as text only.
  """
  use FretmonkWeb, :live_view

  alias Fretmonk.Plans
  alias Fretmonk.Plans.Plan
  alias Fretmonk.Publications
  alias FretmonkWeb.Duration

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(page_title: gettext("page_title.plans"))
     |> assign(request_id: Ecto.UUID.generate(), status: nil, limit_notice: nil)
     |> assign(renaming_id: nil, rename_form: nil, rename_error: nil)
     |> assign(plans_count: 0, has_active?: false, active_count: 0)
     |> stream_configure(:plans, dom_id: &"plans-#{&1.id}")
     |> stream(:plans, [])
     |> load_rows()}
  end

  @impl true
  def handle_event("create_plan", params, socket) do
    scope = socket.assigns.current_scope
    request_id = Map.get(params, "request_id", socket.assigns.request_id)

    case guarded(fn -> Plans.create_plan(scope, request_id, :default) end) do
      {:ok, %{plan: plan}} -> {:noreply, push_navigate(socket, to: ~p"/plan/#{plan.id}")}
      {:limit, limit} -> {:noreply, plans_limit(socket, limit)}
      _refusal -> {:noreply, put_flash(socket, :error, gettext("plan.error.action_failed"))}
    end
  end

  def handle_event("activate_plan", %{"plan_id" => plan_id} = params, socket) do
    scope = socket.assigns.current_scope
    request_id = Map.get(params, "request_id", socket.assigns.request_id)

    case guarded(fn -> Plans.activate_plan(scope, request_id, plan_id) end) do
      {:ok, _} -> {:noreply, done(socket, gettext("plan.status.activated"))}
      {:limit, :active_plans} -> {:noreply, active_limit(socket)}
      :gone -> {:noreply, not_found(socket)}
      _failure -> {:noreply, put_flash(socket, :error, gettext("plan.error.action_failed"))}
    end
  end

  def handle_event("deactivate_plan", %{"plan_id" => plan_id} = params, socket) do
    scope = socket.assigns.current_scope
    request_id = Map.get(params, "request_id", socket.assigns.request_id)

    case guarded(fn -> Plans.deactivate_plan(scope, request_id, plan_id) end) do
      {:ok, _} -> {:noreply, done(socket, gettext("plan.status.deactivated"))}
      :gone -> {:noreply, not_found(socket)}
      _failure -> {:noreply, put_flash(socket, :error, gettext("plan.error.action_failed"))}
    end
  end

  def handle_event("duplicate_plan", %{"plan_id" => plan_id} = params, socket) do
    scope = socket.assigns.current_scope
    request_id = Map.get(params, "request_id", socket.assigns.request_id)

    case guarded(fn -> Plans.duplicate_plan(scope, request_id, plan_id) end) do
      {:ok, %{plan: copy}} ->
        {:noreply,
         socket
         |> done(gettext("plan.status.duplicated"))
         |> open_rename(copy.id, copy.name)
         |> load_rows()}

      {:limit, limit} ->
        {:noreply, plans_limit(socket, limit)}

      :gone ->
        {:noreply, not_found(socket)}

      _failure ->
        {:noreply, put_flash(socket, :error, gettext("plan.error.action_failed"))}
    end
  end

  def handle_event("rename_plan", %{"plan_id" => plan_id}, socket) do
    case Plans.get_plan(socket.assigns.current_scope, plan_id) do
      %Plan{} = plan -> {:noreply, socket |> open_rename(plan.id, plan.name) |> load_rows()}
      nil -> {:noreply, not_found(socket)}
    end
  end

  def handle_event("close_plan_form", _params, socket),
    do: {:noreply, socket |> close_rename() |> load_rows()}

  def handle_event("validate_plan_name", %{"plan" => %{"name" => name}}, socket) do
    {:noreply,
     socket
     |> assign(rename_form: name_form(name), rename_error: name_error(to_string(name)))
     |> load_rows()}
  end

  def handle_event("save_rename", %{"plan" => %{"name" => name}} = params, socket) do
    scope = socket.assigns.current_scope
    request_id = Map.get(params, "request_id", socket.assigns.request_id)
    plan_id = socket.assigns.renaming_id

    case plan_id &&
           guarded(fn -> Plans.rename_plan(scope, request_id, plan_id, to_string(name)) end) do
      {:ok, _} ->
        {:noreply, socket |> close_rename() |> done(gettext("plan.status.renamed"))}

      {:invalid, errors} ->
        {:noreply, invalid_name(socket, name, errors)}

      {:read_only, :plan, %{limit: limit}} ->
        {:noreply, socket |> close_rename() |> read_only_notice(limit) |> load_rows()}

      :gone ->
        {:noreply, not_found(socket)}

      nil ->
        {:noreply, socket}

      _failure ->
        {:noreply, put_flash(socket, :error, gettext("plan.error.action_failed"))}
    end
  end

  # Answers the two-press delete button (assets/js/two_press_delete.ts): the row goes either
  # way once the plan is gone; an active plan leaves the other active plans as they are.
  def handle_event("delete_plan", %{"plan_id" => plan_id} = params, socket) do
    scope = socket.assigns.current_scope
    request_id = Map.get(params, "request_id", socket.assigns.request_id)

    case guarded(fn -> Plans.delete_plan(scope, request_id, plan_id) end) do
      {:ok, _} ->
        message = gettext("plan.status.deleted")
        socket = socket |> close_rename_for(plan_id) |> done(message)
        {:reply, %{status: "deleted", message: message}, socket}

      :gone ->
        {:reply, %{status: "gone"}, not_found(socket)}

      _failure ->
        {:reply, %{status: "failed", message: gettext("plan.error.action_failed")}, socket}
    end
  end

  # Move up / Move down (FR-007, FR-013). The announcement goes through the `.KeepOrderFocus`
  # hook because `#plans-announcer` is `phx-update="ignore"`. Every outcome re-streams the rows.
  def handle_event(
        "move_plan",
        %{"plan_id" => plan_id, "direction" => direction} = params,
        socket
      ) do
    scope = socket.assigns.current_scope
    request_id = Map.get(params, "request_id", socket.assigns.request_id)

    case guarded(fn -> Plans.move_plan(scope, request_id, plan_id, direction) end) do
      {:ok, %{plan_id: moved_id, position: position, count: count}} ->
        name = plan_name(scope, moved_id)

        {:noreply,
         socket
         |> assign(request_id: Ecto.UUID.generate(), status: nil)
         |> load_rows()
         |> push_event("kept-week-stale", %{})
         |> push_event("plans:announce", %{
           text: gettext("plans.move.announced", name: name, position: position, count: count)
         })}

      {:stale, :edge} ->
        {:noreply, load_rows(socket)}

      {:stale, _} ->
        {:noreply, socket |> assign(status: gettext("plans.move.stale")) |> load_rows()}

      :gone ->
        {:noreply, not_found(socket)}

      {:invalid, _} ->
        {:noreply, put_flash(socket, :error, gettext("plans.error.move_invalid"))}

      _failure ->
        {:noreply, put_flash(socket, :error, gettext("plan.error.action_failed"))}
    end
  end

  def handle_event(_event, _params, socket), do: {:noreply, socket}

  defp plan_name(scope, plan_id) do
    case Plans.get_plan(scope, plan_id) do
      %Plan{name: name} -> name
      nil -> ""
    end
  end

  # A database failure is not the user's fault: nothing changed, say so.
  defp guarded(fun) do
    fun.()
  rescue
    _error in [DBConnection.ConnectionError, Postgrex.Error] -> :failed
  end

  defp done(socket, status) do
    socket
    |> assign(request_id: Ecto.UUID.generate(), status: status, limit_notice: nil)
    |> load_rows()
    |> push_event("kept-week-stale", %{})
  end

  defp not_found(socket) do
    socket
    |> put_flash(:error, gettext("plan.not_found"))
    |> close_rename()
    |> load_rows()
  end

  # A refused activation changed nothing: show the Neutral limit notice beside the list, with
  # the deactivate hint (FR-005).
  defp active_limit(socket) do
    limit = Plans.max_active_plans(socket.assigns.current_scope)

    assign(socket,
      limit_notice: %{
        id: "active-plans-limit-notice",
        kind: :active_plans,
        limit: limit,
        count: nil
      }
    )
  end

  # A rename the server refused because the plan is read-only (a stale screen): the same notice
  # as the one on the Plan screen.
  defp read_only_notice(socket, limit) do
    assign(socket,
      limit_notice: %{
        id: "plans-read-only-notice",
        kind: :read_only_plan,
        limit: limit,
        count: nil
      }
    )
  end

  defp plans_limit(socket, %{limit: limit, count: count}) do
    assign(socket,
      limit_notice: %{id: "plans-limit-notice", kind: :plans, limit: limit, count: count}
    )
  end

  defp open_rename(socket, id, name) do
    assign(socket,
      renaming_id: id,
      rename_form: name_form(name),
      rename_error: nil,
      request_id: Ecto.UUID.generate()
    )
  end

  defp close_rename(socket),
    do: assign(socket, renaming_id: nil, rename_form: nil, rename_error: nil)

  defp close_rename_for(%{assigns: %{renaming_id: id}} = socket, id), do: close_rename(socket)
  defp close_rename_for(socket, _plan_id), do: socket

  defp name_form(name), do: to_form(%{"name" => name}, as: :plan)

  defp invalid_name(socket, name, errors) do
    message = Map.get(errors, :name) && name_error(to_string(name))

    socket
    |> assign(
      rename_form: name_form(name),
      rename_error: message || dgettext("errors", "plan.error.name_invalid")
    )
    |> load_rows()
  end

  # The first validation message for `name`, translated, or `nil` when it is acceptable.
  defp name_error(name) do
    case Plan.name_changeset(%Plan{}, %{name: name}).errors do
      [{:name, error} | _] -> FretmonkWeb.CoreComponents.translate_error(error)
      [] -> nil
    end
  end

  defp load_rows(socket) do
    scope = socket.assigns.current_scope
    marks = Publications.marks(scope)

    rows =
      scope
      |> Plans.list_plan_rows()
      |> Enum.map(&Map.put(&1, :publication, Map.get(marks, &1.id)))

    editable = Plans.editable_plan_ids(scope)
    rows = Enum.map(rows, &Map.put(&1, :read_only?, Plans.read_only_id?(editable, &1.id)))
    rows = rank_active(rows)

    socket
    |> assign(
      plans_count: length(rows),
      has_active?: Enum.any?(rows, & &1.active),
      active_count: Enum.count(rows, & &1.active)
    )
    |> stream(:plans, rows, reset: true)
  end

  # Active rows come first in plan order: mark each with its 1-based place for the move controls.
  defp rank_active(rows) do
    {active, inactive} = Enum.split_with(rows, & &1.active)

    ranked =
      active
      |> Enum.with_index(1)
      |> Enum.map(fn {row, rank} -> Map.put(row, :rank, rank) end)

    ranked ++ Enum.map(inactive, &Map.put(&1, :rank, nil))
  end

  defp published?(%{publication: %{status: :published}}), do: true
  defp published?(_row), do: false

  defp team_withdrawn?(%{publication: %{status: :withdrawn_by_team}}), do: true
  defp team_withdrawn?(_row), do: false

  defp summary(%{week_minutes: 0}), do: gettext("plans.no_blocks")

  defp summary(%{week_minutes: minutes, study_days: days}) do
    ngettext("plans.summary.one", "plans.summary.other", days,
      count: days,
      duration: Duration.format_total(minutes)
    )
  end

  defp author(%{source_author: "team"}), do: gettext("gallery.author.team")
  defp author(%{source_author: author}), do: author

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.frame
      current_scope={@current_scope}
      current_destination={@current_destination}
      flash={@flash}
    >
      <.page_header id="plans-header">
        <:back>
          <.back_link id="plans-back" navigate={~p"/plan"}>{gettext("plans.back")}</.back_link>
        </:back>
        <:title>
          <h1 id="plans-heading" tabindex="-1">{gettext("plans.title")}</h1>
        </:title>
        <:subtitle>
          <p id="plans-intro">{gettext("plans.intro")}</p>
        </:subtitle>
        <:aside>
          <button
            type="button"
            id="plans-new"
            class="primary-button"
            phx-click="create_plan"
            phx-value-request_id={@request_id}
            phx-disable-with={gettext("plan.creating")}
          >
            <.icon name="hero-plus" />
            {gettext("plans.new")}
          </button>
        </:aside>
      </.page_header>

      <p :if={@status} id="plans-action-status" role="status" class="plan-notice">{@status}</p>

      <.limit_notice
        :if={@limit_notice}
        id={@limit_notice.id}
        kind={@limit_notice.kind}
        limit={@limit_notice.limit}
        count={@limit_notice.count}
      />

      <p
        :if={@plans_count > 0 and not @has_active?}
        id="plans-no-active-notice"
        role="status"
        class="plan-notice"
      >
        {gettext("plan.list.no_active_notice")}
      </p>

      <div
        id="plans-region"
        phx-hook="PlansList"
        data-failed-message={gettext("plan.error.action_failed")}
      >
        <p id="plans-announcer" class="sr-only" role="status" aria-live="polite" phx-update="ignore">
        </p>

        <ul
          :if={@plans_count > 0}
          id="plans-list"
          class="plans-list"
          phx-update="stream"
          phx-hook=".KeepOrderFocus"
        >
          <li
            :for={{id, row} <- @streams.plans}
            id={id}
            class="plans-row"
            data-active={row.active && "true"}
          >
            <.plan_row
              row={row}
              request_id={@request_id}
              active_count={@active_count}
              renaming?={@renaming_id == row.id}
              rename_form={@rename_form}
              rename_error={@rename_error}
            />
          </li>
        </ul>
        <script :type={Phoenix.LiveView.ColocatedHook} name=".KeepOrderFocus">
          export default {
            mounted() {
              this.pressed = null
              this.el.addEventListener("click", (event) => {
                const button = event.target.closest("[id^='plans-move-']")
                if (button) this.pressed = button.id
              })
              this.handleEvent("plans:announce", ({text}) => {
                const el = document.getElementById("plans-announcer")
                if (el) el.textContent = text
              })
            },
            updated() {
              if (!this.pressed) return
              const button = document.getElementById(this.pressed)
              if (button) button.focus()
              this.pressed = null
            }
          }
        </script>
        <section
          :if={@plans_count == 0}
          id="plans-empty"
          class="card empty-state plans-empty"
          aria-labelledby="plans-empty-title"
        >
          <h2 id="plans-empty-title">{gettext("plans.empty.title")}</h2>
          <p>{gettext("plans.empty.text")}</p>
          <div class="plans-empty-wells">
            <.link navigate={~p"/gallery"} id="plans-empty-gallery" class="plans-empty-well">
              <span class="plans-empty-well-title">{gettext("plans.empty.ready.title")}</span>
              <span class="plans-empty-well-text">{gettext("plans.empty.ready.text")}</span>
            </.link>
            <button
              type="button"
              id="plans-empty-scratch"
              class="plans-empty-well"
              phx-click="create_plan"
              phx-value-request_id={@request_id}
              phx-disable-with={gettext("plan.creating")}
            >
              <span class="plans-empty-well-title">{gettext("plans.empty.scratch.title")}</span>
              <span class="plans-empty-well-text">{gettext("plans.empty.scratch.text")}</span>
            </button>
          </div>
        </section>
      </div>
    </Layouts.frame>
    """
  end

  attr :row, :map, required: true
  attr :request_id, :string, required: true
  attr :active_count, :integer, default: 0
  attr :renaming?, :boolean, default: false
  attr :rename_form, :any, default: nil
  attr :rename_error, :string, default: nil

  defp plan_row(assigns) do
    ~H"""
    <div class="plans-row-main">
      <h2 :if={!@renaming?} id={"plans-name-#{@row.id}"} class="plans-row-name" data-user-data>
        {@row.name}
      </h2>
      <.form
        :if={@renaming?}
        for={@rename_form}
        id={"plans-rename-form-#{@row.id}"}
        class="plan-name-form plans-rename-form"
        phx-change="validate_plan_name"
        phx-submit="save_rename"
        phx-window-keydown="close_plan_form"
        phx-key="Escape"
      >
        <input type="hidden" name="request_id" value={@request_id} />
        <div class="field">
          <label for={"plans-rename-form-#{@row.id}-name"} class="field-label">
            {gettext("plan.name.label")}
          </label>
          <input
            type="text"
            class="text-input"
            id={"plans-rename-form-#{@row.id}-name"}
            name={@rename_form[:name].name}
            value={@rename_form[:name].value}
            autocomplete="off"
            maxlength="200"
            aria-invalid={if(@rename_error, do: "true")}
            aria-describedby={if(@rename_error, do: "plans-rename-form-#{@row.id}-error")}
            phx-hook=".SelectName"
          />
          <script :type={Phoenix.LiveView.ColocatedHook} name=".SelectName">
            export default {
              mounted() {
                this.el.focus()
                this.el.select()
              }
            }
          </script>
          <p
            :if={@rename_error}
            id={"plans-rename-form-#{@row.id}-error"}
            class="field-error"
            role="alert"
          >
            {@rename_error}
          </p>
        </div>
        <div class="plan-name-actions">
          <button type="submit" class="secondary-button">{gettext("plan.rename.save")}</button>
          <button type="button" class="outline-button" phx-click="close_plan_form">
            {gettext("plan.rename.cancel")}
          </button>
        </div>
      </.form>
      <p id={"plans-summary-#{@row.id}"} class="plans-row-summary">{summary(@row)}</p>
      <ul
        :if={
          @row.active or @row.read_only? or @row.origin == :gallery or published?(@row) or
            team_withdrawn?(@row)
        }
        class="plans-row-tags"
        aria-label={gettext("plans.status.label")}
      >
        <li :if={@row.active} id={"plans-active-tag-#{@row.id}"} class="tag tag-active">
          {gettext("plans.status.active")}
        </li>
        <li :if={@row.read_only?} class="contents">
          <.read_only_tag id={"plans-read-only-tag-#{@row.id}"} />
        </li>
        <li :if={@row.origin == :gallery} id={"plans-copied-tag-#{@row.id}"} class="tag">
          <%= if @row.source_author == "team" do %>
            {gettext("plans.status.copied_from_team")}
          <% else %>
            {gettext("plans.status.copied_from", author: author(@row))}
          <% end %>
        </li>
        <li :if={published?(@row)} id={"plans-published-#{@row.id}"} class="tag">
          {gettext("plan.published")}
        </li>
        <li :if={team_withdrawn?(@row)} id={"plans-team-withdrawn-#{@row.id}"} class="tag">
          {gettext("plan.team_withdrawn.tag")}
        </li>
        <li
          :if={published?(@row) and @row.publication.changed?}
          id={"plans-unpublished-#{@row.id}"}
          class="tag"
        >
          {gettext("plan.unpublished_changes")}
        </li>
      </ul>
    </div>
    <div class="plans-row-actions">
      <FretmonkWeb.PlanComponents.move_controls
        :if={@row.active and @active_count >= 2}
        plan_id={@row.id}
        name={@row.name}
        request_id={@request_id}
        first?={@row.rank == 1}
        last?={@row.rank == @active_count}
      />
      <.link
        navigate={~p"/plan/#{@row.id}"}
        id={"plans-open-#{@row.id}"}
        class="outline-button"
        aria-label={gettext("plans.open_named", name: @row.name)}
      >
        {gettext("plans.open")}
      </.link>
      <button
        :if={!@row.active}
        type="button"
        id={"plans-activate-#{@row.id}"}
        class="secondary-button"
        aria-label={gettext("plan.activate_named", name: @row.name)}
        phx-click="activate_plan"
        phx-value-plan_id={@row.id}
        phx-value-request_id={@request_id}
      >
        {gettext("plan.activate")}
      </button>
      <button
        :if={@row.active}
        type="button"
        id={"plans-deactivate-#{@row.id}"}
        class="outline-button"
        aria-label={gettext("plan.deactivate_named", name: @row.name)}
        phx-click="deactivate_plan"
        phx-value-plan_id={@row.id}
        phx-value-request_id={@request_id}
      >
        {gettext("plan.deactivate")}
      </button>
      <button
        type="button"
        id={"plans-duplicate-#{@row.id}"}
        class="outline-button"
        aria-label={gettext("plans.duplicate_named", name: @row.name)}
        phx-click="duplicate_plan"
        phx-value-plan_id={@row.id}
        phx-value-request_id={@request_id}
      >
        {gettext("plan.duplicate")}
      </button>
      <button
        :if={!@row.read_only?}
        type="button"
        id={"plans-rename-#{@row.id}"}
        class="outline-button"
        aria-label={gettext("plans.rename_named", name: @row.name)}
        phx-click="rename_plan"
        phx-value-plan_id={@row.id}
      >
        {gettext("plan.rename")}
      </button>
      <button
        type="button"
        id={"plans-delete-#{@row.id}"}
        class="delete-button outline-button"
        data-two-press-delete
        data-delete-event="delete_plan"
        data-plan-id={@row.id}
        data-request-id={@request_id}
        data-state="idle"
        data-hint-id={"plans-delete-hint-#{@row.id}"}
        data-hint={delete_hint(@row, @active_count)}
        aria-label={gettext("plans.delete_named", name: @row.name)}
        data-idle-label={gettext("plans.delete_named", name: @row.name)}
        data-confirm-label={confirm_label(@row, @active_count)}
      >
        <span class="delete-idle">{gettext("plan.delete")}</span>
        <span class="delete-armed">{gettext("common.confirm_delete")}</span>
      </button>
    </div>
    <p id={"plans-delete-hint-#{@row.id}"} class="plans-delete-hint" aria-live="polite"></p>
    <p id={"delete-error-#{@row.id}"} class="field-error plans-delete-error" role="alert"></p>
    """
  end

  defp delete_hint(%{name: name} = row, active_count) do
    [
      gettext("plans.delete.hint", name: name),
      active_note(row, active_count),
      published?(row) && gettext("plans.delete.withdraws_publication")
    ]
    |> Enum.filter(& &1)
    |> Enum.join(" ")
  end

  defp confirm_label(%{name: name} = row, active_count) do
    [
      gettext("plans.delete.confirm_named", name: name),
      active_note(row, active_count),
      published?(row) && gettext("plans.delete.withdraws_publication")
    ]
    |> Enum.filter(& &1)
    |> Enum.join(". ")
  end

  # An inactive plan has nothing to note; an active one says whether other plans stay active.
  defp active_note(%{active: true}, active_count) when active_count > 1,
    do: gettext("plan.delete.other_active_note")

  defp active_note(%{active: true}, _active_count), do: gettext("plan.delete.only_active_note")
  defp active_note(_row, _active_count), do: nil
end
