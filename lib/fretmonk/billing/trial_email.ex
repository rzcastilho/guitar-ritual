defmodule Fretmonk.Billing.TrialEmail do
  @moduledoc """
  The emails of the trial (spec 072, contracts/trial-api.md § Emails).

  The `:announcement` goes to each account that received a trial when sales opened (FR-024): sales
  are open, what Free and Pro are with the prices, that the 14 days of Pro start today and when
  they end, that nothing is charged without an explicit purchase, that nothing is deleted when Pro
  ends, and where the plans page is. The `:ending_soon` goes to an account whose trial ends in
  `Entitlements.trial_notice_hours/0` hours and has not been paid for (FR-023): what changes when
  it ends (the Pro tools and larger limits stop; what exceeds the Free limits turns read-only),
  what does not (the daily loop, the data, export and deletion; nothing is deleted) and where the
  plans page is. Written in the account's language at send time (`users.locale`,
  English when it is not a supported one), with a text and an HTML part of the same content.

  No card data, no other person's data, no marketing, no tracking (FR-026).
  """
  use Gettext, backend: FretmonkWeb.Gettext

  import Phoenix.HTML, only: [html_escape: 1, safe_to_string: 1]

  alias Fretmonk.{Entitlements, Languages}
  alias FretmonkWeb.Format
  alias Swoosh.Email, as: SwooshEmail

  @fallback_language "en-US"

  @kinds [:announcement, :ending_soon]

  @type kind :: :announcement | :ending_soon

  @doc "The email kinds."
  @spec kinds() :: [kind()]
  def kinds, do: @kinds

  @doc """
  The Swoosh email of `kind` for `user`. `data` is a plain-value map (string keys): `"ends_at"`
  is the trial's end as ISO 8601.
  """
  @spec build(kind(), Fretmonk.Accounts.User.t(), map()) :: Swoosh.Email.t()
  def build(kind, user, data) when kind in @kinds and is_map(data) do
    config = Application.get_env(:fretmonk, Fretmonk.Reminders, [])
    language = language(user)
    plans_url = FretmonkWeb.Endpoint.url() <> "/account/pro"

    Gettext.with_locale(FretmonkWeb.Gettext, Languages.gettext_locale(language), fn ->
      texts = texts(kind, data, language)

      SwooshEmail.new()
      |> SwooshEmail.to(user.email)
      |> SwooshEmail.from({gettext("trial.email.from_name"), from_address(config)})
      |> SwooshEmail.subject(texts.subject)
      |> SwooshEmail.text_body(text_body(texts, plans_url))
      |> SwooshEmail.html_body(html_body(texts, plans_url))
      |> SwooshEmail.put_provider_option(:message_stream, "outbound")
      |> SwooshEmail.put_provider_option(:tag, "trial-#{kind}")
      |> SwooshEmail.put_provider_option(:track_opens, false)
      |> SwooshEmail.put_provider_option(:track_links, "None")
    end)
  end

  defp texts(:announcement, data, language) do
    %{
      subject:
        ngettext(
          "trial.email.announcement.subject.one",
          "trial.email.announcement.subject.other",
          Entitlements.trial_days()
        ),
      intro:
        ngettext(
          "trial.email.announcement.intro.one",
          "trial.email.announcement.intro.other",
          Entitlements.trial_days()
        ),
      lines:
        Enum.reject(
          [
            gettext("trial.email.announcement.free"),
            gettext("trial.email.announcement.pro"),
            prices_line(),
            ngettext(
              "trial.email.announcement.trial.one",
              "trial.email.announcement.trial.other",
              Entitlements.trial_days(),
              date: date(data["ends_at"], language)
            ),
            gettext("trial.email.announcement.no_charge"),
            gettext("trial.email.announcement.nothing_deleted")
          ],
          &is_nil/1
        ),
      manage: gettext("trial.email.announcement.plans")
    }
  end

  defp texts(:ending_soon, data, language) do
    %{
      subject: gettext("trial.email.ending_soon.subject"),
      intro: gettext("trial.email.ending_soon.intro", date: date(data["ends_at"], language)),
      lines: [
        gettext("trial.email.ending_soon.changes"),
        gettext("trial.email.ending_soon.unchanged"),
        gettext("trial.email.ending_soon.nothing_deleted")
      ],
      manage: gettext("trial.email.ending_soon.plans")
    }
  end

  defp prices_line do
    with {:ok, usd_monthly} <- Entitlements.price(:usd, :monthly),
         {:ok, usd_yearly} <- Entitlements.price(:usd, :yearly),
         {:ok, brl_monthly} <- Entitlements.price(:brl, :monthly),
         {:ok, brl_yearly} <- Entitlements.price(:brl, :yearly) do
      gettext("trial.email.announcement.prices",
        usd_monthly: Format.money(usd_monthly, :usd),
        usd_yearly: Format.money(usd_yearly, :usd),
        brl_monthly: Format.money(brl_monthly, :brl),
        brl_yearly: Format.money(brl_yearly, :brl)
      )
    else
      _unset -> nil
    end
  end

  defp date(iso, language) when is_binary(iso) do
    case DateTime.from_iso8601(iso) do
      {:ok, datetime, _offset} -> Format.day(datetime, language)
      _invalid -> ""
    end
  end

  defp date(_none, _language), do: ""

  defp language(%{locale: locale}) do
    if Languages.supported?(locale), do: locale, else: @fallback_language
  end

  defp from_address(config),
    do: config[:from_email] || "reminders@" <> FretmonkWeb.Endpoint.host()

  defp text_body(texts, plans_url) do
    """
    #{texts.intro}

    #{Enum.join(texts.lines, "\n")}

    #{texts.manage}: #{plans_url}
    """
  end

  defp html_body(texts, plans_url) do
    lines = Enum.map_join(texts.lines, "\n", &~s(<p style="margin:0 0 4px 0;">#{escape(&1)}</p>))

    """
    <!DOCTYPE html>
    <html>
    <body style="margin:0;padding:24px;font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,Helvetica,Arial,sans-serif;">
    <div style="max-width:480px;margin:0 auto;">
    <p style="margin:0 0 16px 0;font-size:18px;line-height:1.4;">#{escape(texts.intro)}</p>
    #{lines}
    <p style="margin:24px 0 0 0;"><a href="#{escape(plans_url)}">#{escape(texts.manage)}</a></p>
    </div>
    </body>
    </html>
    """
  end

  defp escape(text), do: text |> html_escape() |> safe_to_string()
end
