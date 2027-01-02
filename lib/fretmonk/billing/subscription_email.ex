defmodule Fretmonk.Billing.SubscriptionEmail do
  @moduledoc """
  The emails of managing a subscription (spec 071, FR-024; contracts/billing-api.md § Emails).

  Seven kinds, each sent once for the `subscription_events` row that asks for it. Written in the
  account's language at send time (`users.locale`, English when it is not a supported one), with a
  text and an HTML part of the same content. They hold plan, amount, currency, dates and the short
  form of a card (brand and last four digits) only: no error code, no card number, no tracking.

  `data` is the event's plain-value map (string keys, dates as ISO 8601).
  """
  use Gettext, backend: FretmonkWeb.Gettext

  import Phoenix.HTML, only: [html_escape: 1, safe_to_string: 1]

  alias Fretmonk.Languages
  alias FretmonkWeb.Format
  alias Swoosh.Email, as: SwooshEmail

  @fallback_language "en-US"

  @kinds [
    :cancellation_confirmed,
    :cancellation_undone,
    :switch_scheduled,
    :switch_undone,
    :renewal_failed,
    :renewal_not_fixed,
    :card_changed
  ]

  # The `subscription_events.kind` that asks for an email, and the email it asks for (FR-024).
  @event_kinds %{
    cancelled: :cancellation_confirmed,
    cancellation_undone: :cancellation_undone,
    switch_scheduled: :switch_scheduled,
    switch_undone: :switch_undone,
    renewal_failed: :renewal_failed,
    renewal_not_fixed: :renewal_not_fixed,
    card_changed: :card_changed
  }

  @type kind ::
          :cancellation_confirmed
          | :cancellation_undone
          | :switch_scheduled
          | :switch_undone
          | :renewal_failed
          | :renewal_not_fixed
          | :card_changed

  @doc "The seven email kinds."
  @spec kinds() :: [kind()]
  def kinds, do: @kinds

  @doc "The email an event kind asks for, or `nil` when the event has no email (FR-024)."
  @spec for_event(atom()) :: kind() | nil
  def for_event(event_kind), do: Map.get(@event_kinds, event_kind)

  @doc "Whether an event of `event_kind` sends an email."
  @spec emails?(atom()) :: boolean()
  def emails?(event_kind), do: Map.has_key?(@event_kinds, event_kind)

  @doc "The Swoosh email of `kind` for `user`, built from the event's `data`."
  @spec build(kind(), Fretmonk.Accounts.User.t(), map()) :: Swoosh.Email.t()
  def build(kind, user, data) when kind in @kinds and is_map(data) do
    config = Application.get_env(:fretmonk, Fretmonk.Reminders, [])
    language = language(user)
    account_url = FretmonkWeb.Endpoint.url() <> "/account/subscription"

    Gettext.with_locale(FretmonkWeb.Gettext, Languages.gettext_locale(language), fn ->
      texts = texts(kind, data, language)

      SwooshEmail.new()
      |> SwooshEmail.to(user.email)
      |> SwooshEmail.from({gettext("billing.subscription_email.from_name"), from_address(config)})
      |> SwooshEmail.subject(texts.subject)
      |> SwooshEmail.text_body(text_body(texts, account_url))
      |> SwooshEmail.html_body(html_body(texts, account_url))
      |> SwooshEmail.put_provider_option(:message_stream, "outbound")
      |> SwooshEmail.put_provider_option(:tag, "subscription-#{kind}")
      |> SwooshEmail.put_provider_option(:track_opens, false)
      |> SwooshEmail.put_provider_option(:track_links, "None")
    end)
  end

  # `lines` are the facts of the message, one per line; `manage` is the link's label.
  defp texts(:cancellation_confirmed, data, language) do
    lines =
      [
        gettext("billing.subscription_email.cancellation_confirmed.ends",
          date: date(data["ends_at"], language)
        ),
        gettext("billing.subscription_email.cancellation_confirmed.no_more_charges"),
        if(data["switch_discarded"] == true,
          do: gettext("billing.subscription_email.cancellation_confirmed.switch_discarded")
        )
      ]
      |> Enum.reject(&is_nil/1)

    %{
      subject: gettext("billing.subscription_email.cancellation_confirmed.subject"),
      intro: gettext("billing.subscription_email.cancellation_confirmed.intro"),
      lines: lines,
      manage: gettext("billing.subscription_email.cancellation_confirmed.manage")
    }
  end

  defp texts(:cancellation_undone, data, language) do
    %{
      subject: gettext("billing.subscription_email.cancellation_undone.subject"),
      intro: gettext("billing.subscription_email.cancellation_undone.intro"),
      lines: [
        gettext("billing.subscription_email.cancellation_undone.next_charge",
          date: date(data["next_charge_at"], language)
        )
      ],
      manage: gettext("billing.subscription_email.manage")
    }
  end

  defp texts(:switch_scheduled, data, language) do
    %{
      subject: gettext("billing.subscription_email.switch_scheduled.subject"),
      intro: gettext("billing.subscription_email.switch_scheduled.intro"),
      lines: [
        gettext("billing.subscription_email.switch_scheduled.plan",
          plan: plan_name(data["plan"])
        ),
        gettext("billing.subscription_email.switch_scheduled.price",
          price: price(data["amount"], data["currency"])
        ),
        gettext("billing.subscription_email.switch_scheduled.effective",
          date: date(data["effective_at"], language)
        )
      ],
      manage: gettext("billing.subscription_email.manage")
    }
  end

  defp texts(:switch_undone, _data, _language) do
    %{
      subject: gettext("billing.subscription_email.switch_undone.subject"),
      intro: gettext("billing.subscription_email.switch_undone.intro"),
      lines: [gettext("billing.subscription_email.switch_undone.unchanged")],
      manage: gettext("billing.subscription_email.manage")
    }
  end

  defp texts(:renewal_failed, data, language) do
    %{
      subject: gettext("billing.subscription_email.renewal_failed.subject"),
      intro: gettext("billing.subscription_email.renewal_failed.intro"),
      lines: [
        gettext("billing.subscription_email.renewal_failed.how_to_fix"),
        gettext("billing.subscription_email.renewal_failed.grace_ends",
          date: date(data["grace_ends_at"], language)
        )
      ],
      manage: gettext("billing.subscription_email.renewal_failed.manage")
    }
  end

  defp texts(:renewal_not_fixed, _data, _language) do
    %{
      subject: gettext("billing.subscription_email.renewal_not_fixed.subject"),
      intro: gettext("billing.subscription_email.renewal_not_fixed.intro"),
      lines: [
        gettext("billing.subscription_email.renewal_not_fixed.why"),
        gettext("billing.subscription_email.renewal_not_fixed.nothing_deleted")
      ],
      manage: gettext("billing.subscription_email.renewal_not_fixed.manage")
    }
  end

  defp texts(:card_changed, data, _language) do
    %{
      subject: gettext("billing.subscription_email.card_changed.subject"),
      intro: gettext("billing.subscription_email.card_changed.intro"),
      lines: [
        gettext("billing.subscription_email.card_changed.card",
          card: card(data["card_brand"], data["card_last4"])
        )
      ],
      manage: gettext("billing.subscription_email.manage")
    }
  end

  defp plan_name("yearly"), do: gettext("pro_page.period.yearly")
  defp plan_name(_monthly), do: gettext("pro_page.period.monthly")

  defp price(amount, currency) when is_integer(amount) and currency in ["usd", "brl"],
    do: Format.money(amount, if(currency == "brl", do: :brl, else: :usd))

  defp price(_amount, _currency), do: ""

  defp date(iso, language) when is_binary(iso) do
    case DateTime.from_iso8601(iso) do
      {:ok, datetime, _offset} -> Format.day(datetime, language)
      _invalid -> ""
    end
  end

  defp date(_none, _language), do: ""

  # Brand and last four digits, nothing else of the card: "Visa •••• 4242".
  defp card(brand, last4) when is_binary(brand) and is_binary(last4),
    do: "#{brand_name(brand)} •••• #{last4}"

  defp card(_brand, _last4), do: ""

  defp brand_name("amex"), do: "American Express"
  defp brand_name(brand), do: brand |> String.replace("_", " ") |> String.capitalize()

  defp language(%{locale: locale}) do
    if Languages.supported?(locale), do: locale, else: @fallback_language
  end

  defp from_address(config),
    do: config[:from_email] || "reminders@" <> FretmonkWeb.Endpoint.host()

  defp text_body(texts, account_url) do
    """
    #{texts.intro}

    #{Enum.join(texts.lines, "\n")}

    #{texts.manage}: #{account_url}
    """
  end

  defp html_body(texts, account_url) do
    lines = Enum.map_join(texts.lines, "\n", &~s(<p style="margin:0 0 4px 0;">#{escape(&1)}</p>))

    """
    <!DOCTYPE html>
    <html>
    <body style="margin:0;padding:24px;font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,Helvetica,Arial,sans-serif;">
    <div style="max-width:480px;margin:0 auto;">
    <p style="margin:0 0 16px 0;font-size:18px;line-height:1.4;">#{escape(texts.intro)}</p>
    #{lines}
    <p style="margin:24px 0 0 0;"><a href="#{escape(account_url)}">#{escape(texts.manage)}</a></p>
    </div>
    </body>
    </html>
    """
  end

  defp escape(text), do: text |> html_escape() |> safe_to_string()
end
