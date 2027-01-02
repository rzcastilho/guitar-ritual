defmodule FretmonkWeb.SubscriptionLive do
  @moduledoc """
  The Subscription screen (spec 071, contracts/http-routes.md): plan, price, method, next charge
  or end of Pro, and the account's payments with a link to each receipt.

  Access follows `Fretmonk.Billing.subscription_access/1` (FR-001): an account that paid sees the
  screen whatever the sales state; one that never paid is sent to the plans page while sales are
  open and gets the page of an unknown address while they are closed. Nothing is written on mount
  or reload (FR-017); the screen re-reads its rows on every `{:subscription_changed, id}` message.

  The first render comes from the rows alone. On the connected mount the company is read in the
  background (`Billing.refresh/1`, bounded by `provider_wait_ms`): an answer replaces the view, a
  silence or an error marks the data "last known" (FR-022). An action the company does not confirm
  is reported as not done, with what it means for the owner. Nothing here touches practice or the
  tier.
  """
  use FretmonkWeb, :live_view

  import FretmonkWeb.ShellComponents, only: [page_header: 1]

  alias Fretmonk.{Billing, Languages}
  alias FretmonkWeb.{Format, NotFoundError, PublicPages}

  @impl true
  def mount(_params, _session, socket) do
    scope = socket.assigns.current_scope

    case Billing.subscription_access(scope) do
      :screen ->
        if connected?(socket), do: Billing.subscribe(scope)

        {:ok,
         socket
         |> assign(:page_title, gettext("billing.subscription.page_title"))
         |> assign(:confirming, nil)
         |> assign(:switch_summary, nil)
         |> assign(:result, nil)
         |> assign(:card_session, nil)
         |> assign(:last_known, false)
         |> assign_view()
         |> start_refresh()}

      :plans_page ->
        {:ok, push_navigate(socket, to: ~p"/account/pro")}

      :not_found ->
        raise NotFoundError
    end
  end

  # The company's page sends the owner back here (`:card_return`) with its session reference, or
  # with `canceled=1` when they left. Nothing about the card is read from the address (FR-016): the
  # reference only tells which confirmation to wait for.
  @impl true
  def handle_params(
        %{"canceled" => "1"},
        _uri,
        %{assigns: %{live_action: :card_return}} = socket
      ),
      do:
        {:noreply,
         socket |> assign(:card_session, nil) |> assign(:result, {:status, :card_not_changed})}

  def handle_params(
        %{"session_id" => session_id},
        _uri,
        %{assigns: %{live_action: :card_return}} = socket
      )
      when is_binary(session_id) do
    {:noreply, socket |> assign(:card_session, session_id) |> assign_card_result()}
  end

  def handle_params(_params, _uri, socket), do: {:noreply, socket}

  # "Being confirmed" until the company's confirmation is applied, then the result, with no reload.
  @impl true
  def handle_info({:subscription_changed, _id}, socket),
    do: {:noreply, socket |> assign_view() |> assign_card_result()}

  def handle_info(_message, socket), do: {:noreply, socket}

  @impl true
  # The view the task built may be older than an action pressed while it ran: the rows are read again.
  def handle_async(:refresh, {:ok, {:ok, _view}}, socket),
    do: {:noreply, socket |> assign(:last_known, false) |> assign_view() |> assign_card_result()}

  def handle_async(:refresh, _unconfirmed, socket),
    do: {:noreply, assign(socket, :last_known, true)}

  # Only a connected mount reads the company: the first (static) render is from the rows alone.
  defp start_refresh(socket) do
    scope = socket.assigns.current_scope

    if connected?(socket),
      do: start_async(socket, :refresh, fn -> Billing.refresh(scope) end),
      else: socket
  end

  defp assign_card_result(%{assigns: %{card_session: nil}} = socket), do: socket

  defp assign_card_result(%{assigns: %{card_session: session}} = socket) do
    result =
      case Billing.card_change_outcome(socket.assigns.current_scope, session) do
        :changed -> {:status, :card_changed}
        :failed -> {:status, :card_not_changed}
        :pending -> {:status, :card_pending}
      end

    assign(socket, :result, result)
  end

  # Cancelling is two presses (FR-005): `open_cancel` only shows the panel, `confirm_cancel` acts.
  # A second press, or one from another device, finds the state in place and is not an error.
  @impl true
  def handle_event("open_cancel", _params, socket) do
    if :cancel in socket.assigns.view.actions,
      do: {:noreply, socket |> assign(:confirming, :cancel) |> assign(:result, nil)},
      else: {:noreply, socket}
  end

  # Switching is two presses too (FR-012): `open_switch` reads the summary the owner will confirm
  # (new plan, full amount, nothing today, charge date), `confirm_switch` schedules it with the
  # amount shown, and a price that moved since then shows the new summary instead (FR-026).
  def handle_event("open_switch", _params, socket) do
    with true <- :switch in socket.assigns.view.actions,
         {:ok, summary} <- Billing.switch_summary(socket.assigns.current_scope) do
      {:noreply,
       socket
       |> assign(:confirming, :switch)
       |> assign(:switch_summary, summary)
       |> assign(:result, nil)}
    else
      {:error, {:not_allowed, _reason}} ->
        {:noreply, assign(socket, :result, {:alert, :not_allowed})}

      {:error, :price_unset} ->
        {:noreply, assign(socket, :result, {:alert, :not_done})}

      _not_offered ->
        {:noreply, socket}
    end
  end

  def handle_event("confirm_switch", %{"amount" => amount}, socket) do
    case Billing.confirm_switch(socket.assigns.current_scope, amount) do
      {:error, {:price_changed, summary}} ->
        {:noreply,
         socket
         |> assign(:confirming, :switch)
         |> assign(:switch_summary, summary)
         |> assign(:result, {:alert, :price_changed})}

      result ->
        {:noreply,
         socket
         |> assign(:confirming, nil)
         |> assign(:switch_summary, nil)
         |> put_result(switch_result(result))
         |> assign_view()}
    end
  end

  def handle_event("undo_switch", _params, socket) do
    result = Billing.undo_switch(socket.assigns.current_scope)

    {:noreply,
     socket
     |> assign(:confirming, nil)
     |> assign(:switch_summary, nil)
     |> put_result(undo_switch_result(result))
     |> assign_view()}
  end

  # The card is typed on the company's own page: the press only sends the owner there (FR-015,
  # FR-016). The result comes back through `:card_return` and the company's confirmation.
  def handle_event("change_card", _params, socket) do
    base = FretmonkWeb.Endpoint.url() <> "/account/subscription/card/return"

    urls = %{
      success_url: base <> "?session_id={CHECKOUT_SESSION_ID}",
      cancel_url: base <> "?canceled=1"
    }

    case Billing.start_card_change(socket.assigns.current_scope, urls) do
      {:ok, url} ->
        {:noreply, redirect(socket, external: url)}

      {:error, :not_allowed} ->
        {:noreply, assign(socket, :result, {:alert, :not_allowed})}

      {:error, :provider_unavailable} ->
        {:noreply, put_result(socket, {:alert, :card_not_done})}
    end
  end

  def handle_event("close_confirm", _params, socket),
    do: {:noreply, socket |> assign(:confirming, nil) |> assign(:switch_summary, nil)}

  def handle_event("confirm_cancel", _params, socket) do
    result = Billing.cancel(socket.assigns.current_scope)

    {:noreply,
     socket
     |> assign(:confirming, nil)
     |> put_result(cancel_result(result))
     |> assign_view()}
  end

  def handle_event("undo_cancel", _params, socket) do
    result = Billing.undo_cancel(socket.assigns.current_scope)

    {:noreply,
     socket
     |> assign(:confirming, nil)
     |> put_result(undo_result(result))
     |> assign_view()}
  end

  defp cancel_result({:ok, %{ends_at: _}}), do: {:status, :cancelled}
  defp cancel_result({:ok, :already}), do: {:status, :already_cancelled}
  defp cancel_result({:error, :provider_unavailable}), do: {:alert, :cancel_not_done}
  defp cancel_result({:error, :not_allowed}), do: {:alert, :not_allowed}

  defp undo_result({:ok, %{next_charge_at: _}}), do: {:status, :undone}
  defp undo_result({:ok, :already}), do: {:status, :already_undone}
  defp undo_result({:error, :provider_unavailable}), do: {:alert, :undo_cancel_not_done}
  defp undo_result({:error, :not_allowed}), do: {:alert, :not_allowed}

  defp switch_result({:ok, :already}), do: {:status, :already_switch_scheduled}
  defp switch_result({:ok, %Fretmonk.Billing.PlanSwitch{}}), do: {:status, :switch_scheduled}
  defp switch_result({:error, :provider_unavailable}), do: {:alert, :switch_not_done}
  defp switch_result({:error, :price_unset}), do: {:alert, :not_done}
  defp switch_result({:error, :not_allowed}), do: {:alert, :not_allowed}

  defp undo_switch_result({:ok, :undone}), do: {:status, :switch_undone}
  defp undo_switch_result({:ok, :already}), do: {:status, :already_switch_undone}
  defp undo_switch_result({:error, :provider_unavailable}), do: {:alert, :undo_switch_not_done}
  defp undo_switch_result({:error, :not_allowed}), do: {:alert, :not_allowed}

  # An action the company did not confirm also means its data could not be reached: the screen
  # keeps what it has and says so (FR-022).
  @not_done [:cancel_not_done, :undo_cancel_not_done, :switch_not_done, :undo_switch_not_done] ++
              [:card_not_done]

  defp put_result(socket, {:alert, kind} = result) when kind in @not_done,
    do: socket |> assign(:last_known, true) |> assign(:result, result)

  defp put_result(socket, result), do: assign(socket, :result, result)

  defp assign_view(socket) do
    assign(socket, :view, Billing.subscription_view(socket.assigns.current_scope))
  end

  @impl true
  def render(assigns) do
    # A pseudo locale (tests) names no language; dates and links then follow the default one.
    date_locale =
      if Languages.supported?(assigns.locale), do: assigns.locale, else: Languages.default()

    assigns =
      assigns
      |> assign(:date_locale, date_locale)
      |> assign(:terms_path, PublicPages.path(:terms, date_locale))
      |> assign(:privacy_path, PublicPages.path(:privacy, date_locale))

    ~H"""
    <Layouts.frame
      current_scope={@current_scope}
      current_destination={@current_destination}
      flash={@flash}
    >
      <section id="subscription" class="pro">
        <.page_header id="subscription-header">
          <:title>
            <h1 id="subscription-title">{gettext("billing.subscription.title")}</h1>
          </:title>
        </.page_header>

        <section
          id="subscription-summary"
          class="card pro-return"
          aria-labelledby="subscription-summary-title"
          data-kind={@view.kind}
          data-state={@view.state}
          data-plan={@view.plan}
        >
          <h2 id="subscription-summary-title" class="pro-summary-title">
            {state_title(@view.state)}
          </h2>
          <dl class="pro-summary-list">
            <div :if={@view.plan}>
              <dt>{gettext("billing.subscription.plan")}</dt>
              <dd id="subscription-plan">{period_name(@view.plan)}</dd>
            </div>
            <div :if={@view.amount}>
              <dt>{gettext("billing.subscription.price")}</dt>
              <dd id="subscription-price">{Format.money(@view.amount, @view.currency)}</dd>
            </div>
            <div>
              <dt>{gettext("billing.subscription.method")}</dt>
              <dd id="subscription-method">{method_text(@view)}</dd>
            </div>
          </dl>

          <p :if={@view.next_charge_at} id="subscription-next-charge" class="pro-summary-note">
            {gettext("billing.subscription.next_charge",
              date: Format.day(@view.next_charge_at, @date_locale)
            )}
          </p>
          <p :if={@view.ends_at} id="subscription-ends" class="pro-summary-note">
            {ends_text(@view, @date_locale)}
          </p>
        </section>

        <p
          :if={@last_known}
          id="subscription-last-known"
          role="status"
          class="notice notice-neutral"
        >
          {gettext("billing.subscription.last_known")}
        </p>

        <section
          :if={@view.grace}
          id="subscription-grace"
          role="alert"
          class="card pro-return notice notice-error"
          aria-labelledby="subscription-grace-title"
          data-ends-at={DateTime.to_iso8601(@view.grace.grace_ends_at)}
        >
          <h2 id="subscription-grace-title" class="pro-summary-title">
            {gettext("billing.subscription.grace.title")}
          </h2>
          <p id="subscription-grace-body">
            {gettext("billing.subscription.grace.body",
              date: Format.day(@view.grace.grace_ends_at, @date_locale)
            )}
          </p>
          <button
            id="change-card"
            type="button"
            class="primary-button"
            phx-click="change_card"
            phx-disable-with={gettext("billing.subscription.card.working")}
          >
            {gettext("billing.subscription.grace.change_card")}
          </button>
        </section>

        <p
          :if={@view.kind == :card and @view.state in [:past_due, :cancelled]}
          id="switch-unavailable"
          class="pro-summary-note"
        >
          {switch_unavailable(@view.state)}
        </p>

        <p
          :if={@result}
          id="subscription-result"
          role={result_role(@result)}
          data-result={elem(@result, 1)}
          class={[
            "notice",
            if(match?({:alert, _}, @result), do: "notice-error", else: "notice-neutral")
          ]}
        >
          {result_text(@result)}
        </p>

        <div
          :if={
            :cancel in @view.actions or :undo_cancel in @view.actions or
              :switch in @view.actions or (:change_card in @view.actions and is_nil(@view.grace))
          }
          id="subscription-actions"
          class="pro-actions"
        >
          <button
            :if={:cancel in @view.actions and is_nil(@confirming)}
            id="cancel-subscription"
            type="button"
            class="outline-button"
            phx-click="open_cancel"
          >
            {gettext("billing.subscription.cancel.button")}
          </button>
          <button
            :if={:undo_cancel in @view.actions}
            id="undo-cancel"
            type="button"
            class="outline-button"
            phx-click="undo_cancel"
            phx-disable-with={gettext("billing.subscription.cancel.working")}
          >
            {gettext("billing.subscription.undo_cancel.button")}
          </button>
          <button
            :if={:switch in @view.actions and is_nil(@confirming)}
            id="switch-plan"
            type="button"
            class="outline-button"
            phx-click="open_switch"
          >
            {switch_button(@view.plan)}
          </button>
          <button
            :if={:change_card in @view.actions and is_nil(@view.grace)}
            id="change-card"
            type="button"
            class="outline-button"
            phx-click="change_card"
            phx-disable-with={gettext("billing.subscription.card.working")}
          >
            {gettext("billing.subscription.card.change")}
          </button>
        </div>

        <section
          :if={@view.switch}
          id="subscription-switch-scheduled"
          class="card pro-return"
          aria-labelledby="subscription-switch-scheduled-title"
          data-plan={@view.switch.to_plan}
        >
          <h2 id="subscription-switch-scheduled-title" class="pro-summary-title">
            {gettext("billing.subscription.switch.scheduled.title")}
          </h2>
          <p id="subscription-switch-scheduled-body">
            {gettext("billing.subscription.switch.scheduled.body",
              plan: period_name(@view.plan),
              new_plan: period_name(@view.switch.to_plan),
              amount: Format.money(@view.switch.amount, @view.switch.currency),
              date: Format.day(@view.switch.effective_at, @date_locale)
            )}
          </p>
          <div class="pro-actions">
            <button
              id="undo-switch"
              type="button"
              class="outline-button"
              phx-click="undo_switch"
              phx-disable-with={gettext("billing.subscription.switch.working")}
            >
              {gettext("billing.subscription.switch.undo")}
            </button>
          </div>
        </section>

        <section
          :if={(@confirming == :switch and @switch_summary) && :switch in @view.actions}
          id="switch-confirm"
          class="card pro-return"
          aria-labelledby="switch-confirm-title"
          data-amount={@switch_summary.amount}
        >
          <h2 id="switch-confirm-title" class="pro-summary-title">
            {gettext("billing.subscription.switch.title")}
          </h2>
          <ul class="pro-list">
            <li id="switch-confirm-plan">
              {gettext("billing.subscription.switch.new_plan",
                plan: period_name(@switch_summary.to_plan)
              )}
            </li>
            <li id="switch-confirm-amount">
              {gettext("billing.subscription.switch.amount",
                amount: Format.money(@switch_summary.amount, @switch_summary.currency)
              )}
            </li>
            <li id="switch-confirm-nothing-today">
              {gettext("billing.subscription.switch.nothing_today")}
            </li>
            <li id="switch-confirm-date">
              {gettext("billing.subscription.switch.charge_date",
                date: Format.day(@switch_summary.effective_at, @date_locale)
              )}
            </li>
          </ul>
          <div class="pro-actions">
            <button
              id="confirm-switch"
              type="button"
              class="primary-button"
              phx-click="confirm_switch"
              phx-value-amount={@switch_summary.amount}
              phx-disable-with={gettext("billing.subscription.switch.working")}
            >
              {gettext("billing.subscription.switch.confirm")}
            </button>
            <button id="keep-plan" type="button" class="outline-button" phx-click="close_confirm">
              {gettext("billing.subscription.switch.keep")}
            </button>
          </div>
        </section>

        <section
          :if={@confirming == :cancel and :cancel in @view.actions}
          id="cancel-confirm"
          class="card pro-return"
          aria-labelledby="cancel-confirm-title"
        >
          <h2 id="cancel-confirm-title" class="pro-summary-title">
            {gettext("billing.subscription.cancel.title")}
          </h2>
          <ul class="pro-list">
            <li id="cancel-confirm-last-day">
              {gettext("billing.subscription.cancel.last_day",
                date: last_pro_day(@view, @date_locale)
              )}
            </li>
            <li id="cancel-confirm-no-charge">
              {gettext("billing.subscription.cancel.no_more_charges")}
            </li>
            <li id="cancel-confirm-nothing-deleted">
              {gettext("billing.subscription.cancel.nothing_deleted")}
            </li>
          </ul>
          <p class="pro-summary-note">
            <.link id="cancel-confirm-terms" href={@terms_path}>
              {gettext("billing.subscription.terms.terms")}
            </.link>
          </p>
          <div class="pro-actions">
            <button
              id="confirm-cancel"
              type="button"
              class="primary-button"
              phx-click="confirm_cancel"
              phx-disable-with={gettext("billing.subscription.cancel.working")}
            >
              {gettext("billing.subscription.cancel.confirm")}
            </button>
            <button
              id="keep-subscription"
              type="button"
              class="outline-button"
              phx-click="close_confirm"
            >
              {gettext("billing.subscription.cancel.keep")}
            </button>
          </div>
        </section>

        <section
          :if={@view.state == :ended}
          id="subscription-ended"
          class="card pro-return"
          data-reason={@view.ended_reason}
        >
          <%!-- A late payment keeps Pro to its end ("Pro until DATE"): the reason reads then. --%>
          <p :if={is_nil(@view.ends_at)}>{ended_text(@view, @date_locale)}</p>
          <.link
            :if={:buy_again in @view.actions}
            id="subscription-buy-again"
            navigate={~p"/account/pro"}
            class="outline-button"
          >
            {gettext("billing.subscription.buy_again")}
          </.link>
        </section>

        <.link
          :if={@view.kind == :pix and :buy_again in @view.actions}
          id="buy-another-period"
          navigate={~p"/account/pro"}
          class="outline-button"
        >
          {gettext("billing.subscription.buy_another_period")}
        </.link>

        <section id="payments" class="card pro-return" aria-labelledby="payments-title">
          <h2 id="payments-title" class="pro-summary-title">
            {gettext("billing.subscription.payments.title")}
          </h2>
          <ul class="pro-list">
            <li :for={payment <- @view.payments} id={"payment-#{payment.id}"}>
              <span>
                {Format.day(payment.paid_at, @date_locale)} · {payment_plan(payment.plan)} · {period_text(
                  payment,
                  @date_locale
                )}
              </span>
              <strong>{Format.money(payment.amount, payment.currency)}</strong>
              <span class="payment-method">{payment_method(payment)}</span>
              <span
                :if={payment.state != :paid}
                id={"payment-state-#{payment.id}"}
                class="payment-state"
              >
                {payment_state(payment.state)}
              </span>
              <.link
                id={"receipt-link-#{payment.id}"}
                navigate={~p"/account/subscription/receipts/#{payment.id}"}
              >
                {gettext("billing.subscription.payments.receipt")}
              </.link>
            </li>
          </ul>
        </section>

        <p id="subscription-terms" class="pro-summary-note">
          {gettext("billing.subscription.terms.lead")}
          <.link id="subscription-terms-link" href={@terms_path}>
            {gettext("billing.subscription.terms.terms")}
          </.link>
          ·
          <.link id="subscription-privacy-link" href={@privacy_path}>
            {gettext("billing.subscription.terms.privacy")}
          </.link>
        </p>
      </section>
    </Layouts.frame>
    """
  end

  defp switch_button(:yearly), do: gettext("billing.subscription.switch.button.monthly")
  defp switch_button(_plan), do: gettext("billing.subscription.switch.button.yearly")

  defp switch_unavailable(:past_due),
    do: gettext("billing.subscription.switch.unavailable.past_due")

  defp switch_unavailable(:cancelled),
    do: gettext("billing.subscription.switch.unavailable.cancelled")

  defp result_role({:alert, _}), do: "alert"
  defp result_role({:status, _}), do: "status"

  defp result_text({:status, :cancelled}), do: gettext("billing.subscription.cancel.done")

  defp result_text({:status, :already_cancelled}),
    do: gettext("billing.subscription.cancel.already")

  defp result_text({:status, :undone}), do: gettext("billing.subscription.undo_cancel.done")

  defp result_text({:status, :already_undone}),
    do: gettext("billing.subscription.undo_cancel.already")

  defp result_text({:status, :switch_scheduled}),
    do: gettext("billing.subscription.switch.done")

  defp result_text({:status, :already_switch_scheduled}),
    do: gettext("billing.subscription.switch.already")

  defp result_text({:status, :switch_undone}), do: gettext("billing.subscription.switch.undone")

  defp result_text({:status, :already_switch_undone}),
    do: gettext("billing.subscription.switch.already_undone")

  defp result_text({:status, :card_pending}), do: gettext("billing.subscription.card.pending")
  defp result_text({:status, :card_changed}), do: gettext("billing.subscription.card.changed")

  defp result_text({:status, :card_not_changed}),
    do: gettext("billing.subscription.card.not_changed")

  defp result_text({:alert, :price_changed}),
    do: gettext("billing.subscription.switch.price_changed")

  defp result_text({:alert, :cancel_not_done}),
    do: gettext("billing.subscription.not_done.cancel")

  defp result_text({:alert, :undo_cancel_not_done}),
    do: gettext("billing.subscription.not_done.undo_cancel")

  defp result_text({:alert, :switch_not_done}),
    do: gettext("billing.subscription.not_done.switch")

  defp result_text({:alert, :undo_switch_not_done}),
    do: gettext("billing.subscription.not_done.undo_switch")

  defp result_text({:alert, :card_not_done}), do: gettext("billing.subscription.not_done.card")
  defp result_text({:alert, :not_done}), do: gettext("billing.subscription.action.not_done")
  defp result_text({:alert, :not_allowed}), do: gettext("billing.subscription.action.not_allowed")

  # The last Pro day the confirmation shows: the grace's end while one runs, else the period end.
  defp last_pro_day(%{grace: %{grace_ends_at: %DateTime{} = at}}, locale),
    do: Format.day(at, locale)

  defp last_pro_day(%{last_period_end: %DateTime{} = at}, locale), do: Format.day(at, locale)

  defp state_title(:active), do: gettext("billing.subscription.state.active")
  defp state_title(:cancelled), do: gettext("billing.subscription.state.cancelled")
  defp state_title(:past_due), do: gettext("billing.subscription.state.past_due")
  defp state_title(:ended), do: gettext("billing.subscription.state.ended")

  defp period_name(:monthly), do: gettext("billing.subscription.period.monthly")
  defp period_name(:yearly), do: gettext("billing.subscription.period.yearly")
  defp period_name(_plan), do: gettext("billing.subscription.period.unknown")

  defp payment_plan(nil), do: gettext("billing.subscription.period.unknown")
  defp payment_plan(plan), do: period_name(plan)

  defp method_text(%{method_label: label}) when is_binary(label), do: label
  defp method_text(%{method: :pix}), do: "Pix"
  defp method_text(_view), do: gettext("billing.subscription.method.card")

  defp payment_method(%{method_label: label}) when is_binary(label), do: label
  defp payment_method(%{method: :pix}), do: "Pix"
  defp payment_method(_payment), do: gettext("billing.subscription.method.card")

  defp payment_state(:refunded), do: gettext("billing.subscription.payments.state.refunded")
  defp payment_state(:disputed), do: gettext("billing.subscription.payments.state.disputed")

  defp period_text(payment, locale) do
    gettext("billing.subscription.payments.period",
      from: Format.day(payment.covers_from, locale),
      until: Format.day(payment.covers_until, locale)
    )
  end

  defp ends_text(%{kind: :pix} = view, locale),
    do:
      gettext("billing.subscription.ends.no_renewal",
        date: Format.day(view.ends_at, locale)
      )

  defp ends_text(%{kind: :ended} = view, locale),
    do:
      gettext("billing.subscription.ends.no_renewal",
        date: Format.day(view.ends_at, locale)
      )

  defp ends_text(view, locale),
    do: gettext("billing.subscription.ends.cancelled", date: Format.day(view.ends_at, locale))

  defp ended_text(%{ended_reason: :cancelled} = view, locale),
    do: gettext("billing.subscription.ended.cancelled", date: ended_date(view, locale))

  defp ended_text(
         %{ended_reason: :renewal_failed, last_period_end: %DateTime{} = due} = view,
         locale
       ),
       do:
         gettext("billing.subscription.ended.renewal_failed",
           due: Format.day(due, locale),
           date: ended_date(view, locale)
         )

  defp ended_text(%{ended_reason: :pix_ended} = view, locale),
    do: gettext("billing.subscription.ended.pix", date: ended_date(view, locale))

  defp ended_text(_view, _locale), do: gettext("billing.subscription.ended.generic")

  defp ended_date(%{ended_at: %DateTime{} = at}, locale), do: Format.day(at, locale)
  defp ended_date(_view, _locale), do: ""
end
