defmodule FretmonkWeb.GalleryPlanLive do
  @moduledoc """
  One ready-made plan in full, and one of its exercises, read-only (contracts/ui-gallery.md
  § 3–5). The plan is addressed by its team key and the exercise by its template key; the list
  filters ride along in the address so the back links restore the list. There is nothing to
  edit here: the only events are the copy ones (`copy`, `copy_again`, `cancel_copy`, `activate_copy`, `not_now`), which act on the
  scope user's own account, and any other event a client invents is ignored (FR-011).
  """
  use FretmonkWeb, :live_view

  import FretmonkWeb.GalleryComponents

  alias Fretmonk.Accounts.Scope
  alias Fretmonk.{Gallery, Languages, Plans, Reports}
  alias FretmonkWeb.{ClientAddress, PlanPages, PublicPlanLimiter}

  @impl true
  def mount(_params, session, socket) do
    {:ok,
     socket
     |> assign(
       client_address: ClientAddress.from_connect_info(session, peer_data(socket)),
       first_params?: true,
       rate_limited: false
     )
     |> assign(page_title: gettext("page_title.gallery_plan"), bare_title: false, seo: nil)
     |> assign(path_prefix: path_prefix(socket))
     |> assign(
       filters: Gallery.parse_filters(%{}),
       plan: nil,
       exercise: nil,
       copy: nil,
       copy_error: nil,
       warn_again: false,
       report: :closed,
       report_form: nil,
       report_notice: nil,
       report_error: nil,
       sign_in_href: ~p"/sign-in",
       sign_in_required: false,
       noindex: false,
       share_url: nil
     )}
  end

  # The Portuguese-prefix address forces the language of the page (spec 061, R-05).
  defp path_prefix(%{assigns: %{page_language: "pt-BR"}}), do: "/pt-BR"
  defp path_prefix(_socket), do: ""

  # `get_connect_info/2` raises on the dead render, where the session already holds the address.
  defp peer_data(socket), do: if(connected?(socket), do: get_connect_info(socket, :peer_data))

  # A visitor (`current_scope: nil`) reads the same page through the same getters, in the request
  # language; every write below matches only a `%Scope{}` (spec 059, R-02).
  @impl true
  def handle_params(params, uri, %{assigns: %{first_params?: true}} = socket),
    do: read(params, uri, assign(socket, first_params?: false, rate_limited: false))

  def handle_params(params, uri, socket) do
    case count_opening(socket.assigns.client_address) do
      :ok ->
        read(params, uri, assign(socket, rate_limited: false))

      :limited ->
        {:noreply,
         assign(socket,
           rate_limited: true,
           plan: nil,
           exercise: nil,
           report: :closed,
           report_form: nil,
           report_notice: nil,
           report_error: nil,
           sign_in_required: false,
           noindex: true
         )
         |> assign_generic_head()}
    end
  end

  # The request that rendered this page was counted by `PublicPlanGate`, and so was the first
  # `handle_params` of the connected mount (the same opening); each later navigation (a patch to
  # an exercise or back) is one more opening of a plan page (FR-023).
  defp count_opening(nil), do: :ok

  defp count_opening(address) do
    case PublicPlanLimiter.hit(address) do
      :ok -> :ok
      {:limited, _retry_after_s} -> :limited
    end
  end

  defp read(params, uri, socket) do
    filters = Gallery.parse_filters(params)
    scope = socket.assigns.current_scope
    sign_in_href = sign_in_href(uri)

    socket =
      assign(socket,
        filters: filters,
        plan: nil,
        exercise: nil,
        report: :closed,
        report_form: nil,
        report_notice: nil,
        report_error: nil,
        sign_in_required: false,
        sign_in_href: sign_in_href
      )
      |> assign_generic_head()

    case fetch(
           socket.assigns.live_action,
           scope,
           params,
           content_language(socket),
           forced?(socket)
         ) do
      {:plan, plan} ->
        report = if reported?(scope, plan), do: :sent, else: :closed

        {:noreply,
         socket
         |> assign(plan: plan, report: report, noindex: false)
         |> assign_plan_head(plan)}

      {:exercise, view} ->
        {:noreply, assign(socket, exercise: view, noindex: false)}

      :not_found ->
        {:noreply, assign(socket, noindex: true)}

      # Not public: the page asks for sign-in and holds nothing of the plan (FR-017).
      :sign_in_required ->
        {:noreply, assign(socket, sign_in_required: true, noindex: true)}
    end
  end

  # A reader signed in reads in their own language, unless the address forces one (`forced?`).
  defp fetch(:show, scope, params, language, forced?),
    do: wrap(:plan, get_plan(scope, params["key"], language, forced?))

  defp fetch(:exercise, scope, params, language, forced?),
    do: wrap(:exercise, get_plan_exercise(scope, params, language, forced?))

  defp fetch(:publication, reader, params, _language, _forced?),
    do: wrap(:plan, Gallery.get_publication(reader, params["id"]))

  defp fetch(:publication_exercise, reader, params, _language, _forced?),
    do: wrap(:exercise, Gallery.get_publication_exercise(reader, params["id"], params["ref"]))

  defp get_plan(%Scope{} = scope, key, _language, false), do: Gallery.get_plan(scope, key)
  defp get_plan(reader, key, language, _forced?), do: Gallery.get_plan(reader, key, language)

  defp get_plan_exercise(%Scope{} = scope, params, _language, false),
    do: Gallery.get_plan_exercise(scope, params["key"], params["template_key"])

  defp get_plan_exercise(reader, params, language, _forced?),
    do: Gallery.get_plan_exercise(reader, params["key"], params["template_key"], language)

  defp forced?(%{assigns: %{page_language: code}}) when is_binary(code), do: true
  defp forced?(_socket), do: false

  # Every state but a readable plan carries today's generic head and nothing of the plan.
  defp assign_generic_head(socket),
    do:
      assign(socket, seo: nil, bare_title: false, page_title: gettext("page_title.gallery_plan"))

  # A readable plan: its title as written, the short description and the preferred address.
  defp assign_plan_head(socket, plan) do
    title = PlanPages.plan_title(plan)

    assign(socket,
      seo: PlanPages.head(plan, socket.assigns[:locale]),
      share_url: PlanPages.share_url(plan, socket.assigns[:locale]),
      page_title: title,
      bare_title: title == ""
    )
  end

  defp wrap(kind, {:ok, found}), do: {kind, found}
  defp wrap(_kind, {:error, reason}), do: reason

  defp reported?(%Scope{} = scope, %{kind: :community, id: id}), do: Reports.reported?(scope, id)
  defp reported?(_reader, _plan), do: false

  defp content_language(%{assigns: %{locale: locale}}) when is_binary(locale),
    do: Languages.content(locale)

  defp content_language(_socket), do: Languages.content(Languages.default())

  # Where "Sign in" leads: back to this page, filters included, never outside the product.
  defp sign_in_href(uri) do
    %URI{path: path, query: query} = URI.parse(uri)
    return_to = FretmonkWeb.ReturnTo.sanitize(if(query, do: path <> "?" <> query, else: path))
    "/sign-in?" <> URI.encode_query(return_to: return_to)
  end

  # A visitor has no account to act for: no event writes anything (spec 059, R-02).
  @impl true
  def handle_event(_event, _params, %{assigns: %{current_scope: nil}} = socket),
    do: {:noreply, socket}

  def handle_event("copy", %{"request_id" => request_id}, socket),
    do: run_copy(socket, request_id, false)

  def handle_event("copy_again", %{"request_id" => request_id}, socket),
    do: run_copy(socket, request_id, true)

  def handle_event("cancel_copy", _params, %{assigns: %{plan: %{}}} = socket),
    do: {:reply, %{outcome: "cancelled"}, assign(socket, warn_again: false)}

  def handle_event("activate_copy", _params, %{assigns: %{copy: %{id: copy_id}}} = socket) do
    case Plans.activate_plan(socket.assigns.current_scope, Ecto.UUID.generate(), copy_id) do
      {:ok, _} ->
        {:noreply, redirect(socket, to: ~p"/practice")}

      # The copy stays saved, inactive: close the question and say why it was not activated.
      {:limit, :active_plans} ->
        message =
          gettext("plans.error.active_limit",
            count: Plans.max_active_plans(socket.assigns.current_scope)
          )

        {:noreply, assign(socket, copy: nil, copy_error: message)}

      _ ->
        {:noreply, redirect(socket, to: ~p"/plan/#{copy_id}")}
    end
  end

  def handle_event("not_now", _params, %{assigns: %{copy: %{id: copy_id}}} = socket),
    do: {:noreply, redirect(socket, to: ~p"/plan/#{copy_id}")}

  def handle_event("open_report", _params, socket) do
    with_reportable(socket, fn socket ->
      assign(socket,
        report: :open,
        report_form: to_form(Reports.change_form(%{})),
        report_error: nil
      )
    end)
  end

  def handle_event("cancel_report", _params, socket) do
    with_reportable(socket, &assign(&1, report: :closed, report_form: nil, report_error: nil))
  end

  def handle_event("validate_report", %{"report_form" => params}, socket) do
    with_reportable(socket, fn socket ->
      # Errors show only after a send attempt: keep the action the form already has.
      assign(socket, report_form: to_form(Reports.change_form(params)))
    end)
  end

  def handle_event("send_report", %{"report_form" => params}, socket) do
    with_reportable(socket, &send_report(&1, params))
  end

  def handle_event(_event, _params, socket), do: {:noreply, socket}

  # Report events act only on a community plan of another author that is not yet reported.
  defp with_reportable(
         %{assigns: %{plan: %{kind: :community, own?: false}, report: state}} = socket,
         fun
       )
       when state in [:closed, :open],
       do: {:noreply, fun.(socket)}

  defp with_reportable(socket, _fun), do: {:noreply, socket}

  defp send_report(%{assigns: %{plan: plan, current_scope: scope}} = socket, params) do
    case Reports.submit(scope, plan.id, params, url: url(~p"/gallery/publications/#{plan.id}")) do
      {:ok, _report_or_already_reported} ->
        assign(socket,
          report: :sent,
          report_form: nil,
          report_error: nil,
          report_notice: :received
        )

      {:error, %Ecto.Changeset{} = changeset} ->
        assign(socket,
          report_form: to_form(changeset, action: :validate),
          report_error: nil
        )

      {:rate_limited, wait} ->
        assign(socket,
          report_form: to_form(Reports.change_form(params)),
          report_error: rate_limited_message(wait)
        )

      {:error, :not_found} ->
        assign(socket, report: :closed, report_form: nil, report_error: nil)

      {:error, :unavailable} ->
        assign(socket, plan: nil, report: :closed, report_form: nil, report_error: nil)

      _failed ->
        assign(socket, report_error: gettext("report.error.failed"))
    end
  end

  defp rate_limited_message({:minutes, n}) do
    ngettext("report.error.rate_limited_minutes", "report.error.rate_limited_minutes.other", n,
      count: n,
      limit: 10
    )
  end

  defp rate_limited_message({:hours, n}) do
    ngettext("report.error.rate_limited_hours", "report.error.rate_limited_hours.other", n,
      count: n,
      limit: 10
    )
  end

  defp run_copy(%{assigns: %{plan: %{key: key} = plan}} = socket, request_id, again?) do
    scope = socket.assigns.current_scope
    socket = assign(socket, copy_error: nil)

    result =
      if Map.get(plan, :kind) == :community,
        do: Plans.copy_publication(scope, request_id, key, again: again?),
        else: Plans.copy_ready_plan(scope, request_id, key, again: again?)

    case result do
      {:ok, %{plan: copy}} ->
        {:reply, %{outcome: "copied"},
         assign(socket, copy: %{id: copy.id, name: copy.name}, warn_again: false)}

      {:already_copied, _} ->
        {:reply, %{outcome: "warning"}, assign(socket, warn_again: true)}

      {:error, :not_found} ->
        {:reply, %{outcome: "refused"}, assign(socket, plan: nil, copy: nil, warn_again: false)}

      :gone ->
        {:reply, %{outcome: "refused"}, assign(socket, plan: nil, copy: nil, warn_again: false)}

      {:rate_limited, minutes} ->
        message =
          ngettext("plan.copy.rate_limited", "plan.copy.rate_limited.other", minutes,
            count: minutes
          )

        {:reply, %{outcome: "refused"}, assign(socket, copy_error: message)}

      {:limit, limit} ->
        {:reply, %{outcome: "refused"}, assign(socket, copy_error: limit_message(limit))}

      _failed_or_invalid ->
        {:reply, %{outcome: "refused"}, assign(socket, copy_error: gettext("plan.copy.failed"))}
    end
  end

  defp run_copy(socket, _request_id, _again?), do: {:noreply, socket}

  defp limit_message(limit),
    do: dngettext("errors", "plan.error.limit", "plan.error.limit.other", limit, limit: limit)

  defp open_href(%{kind: :community, id: id}, filters, _prefix),
    do: &~p"/gallery/publications/#{id}/exercises/#{&1}?#{query(filters)}"

  defp open_href(%{key: key}, filters, "/pt-BR"),
    do: &~p"/pt-BR/gallery/plans/#{key}/exercises/#{&1}?#{query(filters)}"

  defp open_href(%{key: key}, filters, _prefix),
    do: &~p"/gallery/plans/#{key}/exercises/#{&1}?#{query(filters)}"

  defp exercise_back(%{key: key}, filters, "/pt-BR"),
    do: ~p"/pt-BR/gallery/plans/#{key}?#{query(filters)}"

  defp exercise_back(%{key: key}, filters, _prefix),
    do: ~p"/gallery/plans/#{key}?#{query(filters)}"

  defp exercise_back(%{id: id}, filters, _prefix),
    do: ~p"/gallery/publications/#{id}?#{query(filters)}"

  defp query(filters), do: Gallery.filters_to_params(filters)

  @impl true
  def render(assigns) do
    assigns = assign(assigns, :list_path, ~p"/gallery?#{query(assigns.filters)}")

    ~H"""
    <%= if @current_scope do %>
      <Layouts.frame
        current_scope={@current_scope}
        current_destination={@current_destination}
        flash={@flash}
      >
        <.body
          visitor?={false}
          sign_in_href={@sign_in_href}
          plan={@plan}
          exercise={@exercise}
          sign_in_required={@sign_in_required}
          rate_limited={@rate_limited}
          copy={@copy}
          warn_again={@warn_again}
          copy_error={@copy_error}
          report={@report}
          report_form={@report_form}
          report_notice={@report_notice}
          report_error={@report_error}
          filters={@filters}
          list_path={@list_path}
          path_prefix={@path_prefix}
          share_url={@share_url}
        />
      </Layouts.frame>
    <% else %>
      <Layouts.visitor sign_in_href={@sign_in_href}>
        <.body
          visitor?={true}
          sign_in_href={@sign_in_href}
          plan={@plan}
          exercise={@exercise}
          sign_in_required={@sign_in_required}
          rate_limited={@rate_limited}
          copy={nil}
          warn_again={false}
          copy_error={nil}
          report={:closed}
          report_form={nil}
          report_notice={nil}
          report_error={nil}
          filters={@filters}
          list_path={@list_path}
          path_prefix={@path_prefix}
          share_url={@share_url}
        />
      </Layouts.visitor>
    <% end %>
    """
  end

  attr :visitor?, :boolean, required: true
  attr :sign_in_href, :string, required: true
  attr :plan, :map, default: nil
  attr :exercise, :map, default: nil
  attr :sign_in_required, :boolean, default: false
  attr :rate_limited, :boolean, default: false
  attr :copy, :any, default: nil
  attr :warn_again, :boolean, required: true
  attr :copy_error, :any, default: nil
  attr :report, :atom, required: true
  attr :report_form, :any, default: nil
  attr :report_notice, :atom, default: nil
  attr :report_error, :any, default: nil
  attr :filters, :map, required: true
  attr :list_path, :string, required: true
  attr :path_prefix, :string, default: ""
  attr :share_url, :string, default: nil

  # The page body is the same for everyone (FR-007); only `visitor?` removes the account actions.
  defp body(assigns) do
    ~H"""
    <%= cond do %>
      <% @rate_limited -> %>
        <.rate_limited />
      <% @plan -> %>
        <.week
          plan={@plan}
          visitor?={@visitor?}
          sign_in_href={@sign_in_href}
          copy={@copy}
          warn_again={@warn_again}
          copy_error={@copy_error}
          report={@report}
          report_form={@report_form}
          report_notice={@report_notice}
          report_error={@report_error}
          back_href={@list_path}
          open_href={open_href(@plan, @filters, @path_prefix)}
          share_url={@share_url}
        />
      <% @exercise -> %>
        <.exercise_view
          view={@exercise}
          back_href={exercise_back(@exercise.plan, @filters, @path_prefix)}
        />
      <% @sign_in_required -> %>
        <.sign_in_required sign_in_href={@sign_in_href} />
      <% true -> %>
        <.unavailable back_href={@list_path} />
    <% end %>
    """
  end
end
