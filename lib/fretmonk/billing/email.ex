defmodule Fretmonk.Billing.Email do
  @moduledoc """
  The emails of buying Pro (spec 070): the payment confirmation and the Pix renewal reminder.

  Written in the account's language (`users.locale`, English when it is not a supported one) with a
  text and an HTML part of the same content. They hold plan, amount, currency and a date only:
  never card or Pix data, no tracking (FR-012, FR-028).
  """
  use Gettext, backend: FretmonkWeb.Gettext

  import Phoenix.HTML, only: [html_escape: 1, safe_to_string: 1]

  alias Fretmonk.Languages
  alias FretmonkWeb.Format
  alias Swoosh.Email, as: SwooshEmail

  @fallback_language "en-US"

  @doc """
  The confirmation of one payment. `details` carries `plan`, `method`, `amount`, `currency` and
  the date Pro is paid until (`covers_until`), which is the next charge for a card and the end of
  Pro for Pix. A Pix buyer who asked for the reminder also gets `stop_url`, the way to stop it.
  """
  @spec confirmation(Fretmonk.Accounts.User.t(), map()) :: Swoosh.Email.t()
  def confirmation(user, details) do
    config = Application.get_env(:fretmonk, Fretmonk.Reminders, [])
    language = language(user)
    account_url = FretmonkWeb.Endpoint.url() <> "/account/pro"

    Gettext.with_locale(FretmonkWeb.Gettext, Languages.gettext_locale(language), fn ->
      texts = texts(details, language)

      SwooshEmail.new()
      |> SwooshEmail.to(user.email)
      |> SwooshEmail.from({texts.from_name, from_address(config)})
      |> SwooshEmail.subject(texts.subject)
      |> SwooshEmail.text_body(text_body(texts, account_url, details[:stop_url]))
      |> SwooshEmail.html_body(html_body(texts, account_url, details[:stop_url]))
      |> put_options("pro-confirmation")
    end)
  end

  @doc """
  The Pix reminder, sent 7 days before Pro ends to a buyer who asked for it (FR-019). `details`
  carries `ends_at` (the end of Pro) and `stop_url`, the personal link that stops such messages.
  It says that nothing renews by itself and where to buy again.
  """
  @spec pix_reminder(Fretmonk.Accounts.User.t(), map()) :: Swoosh.Email.t()
  def pix_reminder(user, %{ends_at: ends_at, stop_url: stop_url}) do
    config = Application.get_env(:fretmonk, Fretmonk.Reminders, [])
    language = language(user)
    account_url = FretmonkWeb.Endpoint.url() <> "/account/pro"

    Gettext.with_locale(FretmonkWeb.Gettext, Languages.gettext_locale(language), fn ->
      texts = %{
        from_name: gettext("billing.email.from_name"),
        subject: gettext("billing.email.pix_reminder.subject"),
        intro: gettext("billing.email.pix_reminder.intro", date: Format.day(ends_at, language)),
        no_renewal: gettext("billing.email.pix_reminder.no_renewal"),
        manage: gettext("billing.email.pix_reminder.buy_again"),
        stop: gettext("billing.email.pix_reminder.stop")
      }

      SwooshEmail.new()
      |> SwooshEmail.to(user.email)
      |> SwooshEmail.from({texts.from_name, from_address(config)})
      |> SwooshEmail.subject(texts.subject)
      |> SwooshEmail.text_body(reminder_text(texts, account_url, stop_url))
      |> SwooshEmail.html_body(reminder_html(texts, account_url, stop_url))
      |> SwooshEmail.header("List-Unsubscribe", "<#{stop_url}>")
      |> put_options("pro-pix-reminder")
    end)
  end

  defp put_options(email, tag) do
    email
    |> SwooshEmail.put_provider_option(:message_stream, "outbound")
    |> SwooshEmail.put_provider_option(:tag, tag)
    |> SwooshEmail.put_provider_option(:track_opens, false)
    |> SwooshEmail.put_provider_option(:track_links, "None")
  end

  defp language(%{locale: locale}) do
    if Languages.supported?(locale), do: locale, else: @fallback_language
  end

  defp from_address(config),
    do: config[:from_email] || "reminders@" <> FretmonkWeb.Endpoint.host()

  defp texts(details, language) do
    price = Format.money(details.amount, details.currency)
    date = Format.day(details.covers_until, language)

    %{
      from_name: gettext("billing.email.from_name"),
      subject: gettext("billing.email.confirmation.subject"),
      intro: gettext("billing.email.confirmation.intro"),
      plan: gettext("billing.email.confirmation.plan", plan: plan_name(details.plan)),
      price: gettext("billing.email.confirmation.price", price: price),
      next: next_line(details.method, date),
      manage: gettext("billing.email.confirmation.manage"),
      stop: details[:stop_url] && gettext("billing.email.pix_reminder.stop")
    }
  end

  defp next_line(:card, date), do: gettext("billing.email.confirmation.next_charge", date: date)
  defp next_line(:pix, date), do: gettext("billing.email.confirmation.ends", date: date)

  defp plan_name(:monthly), do: gettext("pro_page.period.monthly")
  defp plan_name(:yearly), do: gettext("pro_page.period.yearly")

  defp text_body(texts, account_url, stop_url) do
    """
    #{texts.intro}

    #{texts.plan}
    #{texts.price}
    #{texts.next}

    #{texts.manage}: #{account_url}
    #{stop_line(texts, stop_url)}\
    """
  end

  defp stop_line(_texts, nil), do: ""
  defp stop_line(texts, stop_url), do: "\n#{texts.stop}: #{stop_url}\n"

  defp stop_html(_texts, nil), do: ""

  defp stop_html(texts, stop_url),
    do:
      ~s(<p style="margin:16px 0 0 0;font-size:13px;"><a href="#{escape(stop_url)}">#{escape(texts.stop)}</a></p>\n)

  defp reminder_text(texts, account_url, stop_url) do
    """
    #{texts.intro}

    #{texts.no_renewal}

    #{texts.manage}: #{account_url}

    #{texts.stop}: #{stop_url}
    """
  end

  defp reminder_html(texts, account_url, stop_url) do
    """
    <!DOCTYPE html>
    <html>
    <body style="margin:0;padding:24px;font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,Helvetica,Arial,sans-serif;">
    <div style="max-width:480px;margin:0 auto;">
    <p style="margin:0 0 16px 0;font-size:18px;line-height:1.4;">#{escape(texts.intro)}</p>
    <p style="margin:0 0 24px 0;">#{escape(texts.no_renewal)}</p>
    <p style="margin:0;"><a href="#{escape(account_url)}">#{escape(texts.manage)}</a></p>
    <p style="margin:16px 0 0 0;font-size:13px;"><a href="#{escape(stop_url)}">#{escape(texts.stop)}</a></p>
    </div>
    </body>
    </html>
    """
  end

  defp html_body(texts, account_url, stop_url) do
    """
    <!DOCTYPE html>
    <html>
    <body style="margin:0;padding:24px;font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,Helvetica,Arial,sans-serif;">
    <div style="max-width:480px;margin:0 auto;">
    <p style="margin:0 0 16px 0;font-size:18px;line-height:1.4;">#{escape(texts.intro)}</p>
    <p style="margin:0 0 4px 0;">#{escape(texts.plan)}</p>
    <p style="margin:0 0 4px 0;">#{escape(texts.price)}</p>
    <p style="margin:0 0 24px 0;">#{escape(texts.next)}</p>
    <p style="margin:0;"><a href="#{escape(account_url)}">#{escape(texts.manage)}</a></p>
    #{stop_html(texts, stop_url)}</div>
    </body>
    </html>
    """
  end

  defp escape(text), do: text |> html_escape() |> safe_to_string()
end
