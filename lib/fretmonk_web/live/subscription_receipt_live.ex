defmodule FretmonkWeb.SubscriptionReceiptLive do
  @moduledoc """
  One receipt of the account's own payments (spec 071, FR-004, contracts/http-routes.md).

  `Fretmonk.Billing.get_receipt/2` answers `nil` for an unknown id, a malformed id and another
  account's payment alike, and all three get the page of an unknown address. Access does not
  depend on the sales state. The print button only calls `window.print()`; the print styles hide
  the app shell.
  """
  use FretmonkWeb, :live_view

  import FretmonkWeb.ShellComponents, only: [page_header: 1, back_link: 1]

  alias Fretmonk.{Billing, Languages}
  alias FretmonkWeb.{Format, NotFoundError}

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    case Billing.get_receipt(socket.assigns.current_scope, id) do
      nil ->
        raise NotFoundError

      receipt ->
        {:ok,
         socket
         |> assign(:page_title, gettext("billing.subscription.receipt.page_title"))
         |> assign(:receipt, receipt)}
    end
  end

  @impl true
  def render(assigns) do
    date_locale =
      if Languages.supported?(assigns.locale), do: assigns.locale, else: Languages.default()

    assigns = assign(assigns, :date_locale, date_locale)

    ~H"""
    <Layouts.frame
      current_scope={@current_scope}
      current_destination={@current_destination}
      flash={@flash}
    >
      <section id="receipt" class="pro receipt" data-state={@receipt.state}>
        <.page_header id="receipt-header">
          <:back>
            <.back_link id="receipt-back" navigate={~p"/account/subscription"}>
              {gettext("billing.subscription.receipt.back")}
            </.back_link>
          </:back>
          <:title>
            <h1 id="receipt-title">{gettext("billing.subscription.receipt.title")}</h1>
          </:title>
        </.page_header>

        <div class="card pro-return">
          <dl class="pro-summary-list">
            <div>
              <dt>{gettext("billing.subscription.receipt.date")}</dt>
              <dd id="receipt-date">{Format.day(@receipt.payment.paid_at, @date_locale)}</dd>
            </div>
            <div>
              <dt>{gettext("billing.subscription.plan")}</dt>
              <dd id="receipt-plan">{plan_name(@receipt.payment.plan)}</dd>
            </div>
            <div>
              <dt>{gettext("billing.subscription.receipt.period")}</dt>
              <dd id="receipt-period">
                {gettext("billing.subscription.payments.period",
                  from: Format.day(@receipt.payment.covers_from, @date_locale),
                  until: Format.day(@receipt.payment.covers_until, @date_locale)
                )}
              </dd>
            </div>
            <div>
              <dt>{gettext("billing.subscription.receipt.amount")}</dt>
              <dd id="receipt-amount">
                {Format.money(@receipt.payment.amount, @receipt.payment.currency)}
              </dd>
            </div>
            <div>
              <dt>{gettext("billing.subscription.method")}</dt>
              <dd id="receipt-method">{method_text(@receipt)}</dd>
            </div>
            <div>
              <dt>{gettext("billing.subscription.receipt.reference")}</dt>
              <dd id="receipt-reference">{@receipt.payment.provider_ref}</dd>
            </div>
            <div>
              <dt>{gettext("billing.subscription.receipt.seller")}</dt>
              <dd id="receipt-seller">
                {@receipt.seller.name}<span :if={@receipt.seller.identification}> · {@receipt.seller.identification}</span>
              </dd>
            </div>
            <div :if={@receipt.state != :paid}>
              <dt>{gettext("billing.subscription.receipt.state")}</dt>
              <dd id="receipt-state">{state_name(@receipt.state)}</dd>
            </div>
          </dl>

          <button
            id="print-receipt"
            type="button"
            class="outline-button"
            phx-hook=".PrintReceipt"
          >
            {gettext("billing.subscription.receipt.print")}
          </button>
          <script :type={Phoenix.LiveView.ColocatedHook} name=".PrintReceipt">
            export default {
              mounted() {
                this.el.addEventListener("click", () => window.print())
              }
            }
          </script>
        </div>
      </section>
    </Layouts.frame>
    """
  end

  defp plan_name(:monthly), do: gettext("billing.subscription.period.monthly")
  defp plan_name(:yearly), do: gettext("billing.subscription.period.yearly")
  defp plan_name(_plan), do: gettext("billing.subscription.period.unknown")

  defp method_text(%{method_label: label}) when is_binary(label), do: label
  defp method_text(%{payment: %{method: :pix}}), do: "Pix"
  defp method_text(_receipt), do: gettext("billing.subscription.method.card")

  defp state_name(:refunded), do: gettext("billing.subscription.payments.state.refunded")
  defp state_name(:disputed), do: gettext("billing.subscription.payments.state.disputed")
  defp state_name(_state), do: gettext("billing.subscription.payments.state.paid")
end
