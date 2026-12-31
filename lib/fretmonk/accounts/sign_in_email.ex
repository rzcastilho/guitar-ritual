defmodule Fretmonk.Accounts.SignInEmail do
  @moduledoc """
  The sign-in message (contracts/email.md): a text and an HTML part with the same content, in the
  language saved on the link row at request time.

  It carries one button-style link and nothing else about the person or the product: no display
  name, no account information, and no link but the terms and the privacy notice. It is identical
  for addresses with and without an account (FR-011).
  """
  use Gettext, backend: FretmonkWeb.Gettext

  import Phoenix.HTML, only: [html_escape: 1, safe_to_string: 1]

  alias Fretmonk.Accounts.EmailSignInLink
  alias Fretmonk.Languages
  alias Swoosh.Email, as: SwooshEmail

  @tokens_path Path.expand("../../../docs/system-design/tokens.json", __DIR__)
  @external_resource @tokens_path

  # Email clients do not read CSS variables: the values of the design tokens (dark theme) are read
  # at compile time and written inline, as the reminder email does.
  @tokens (fn ->
             tokens =
               @tokens_path
               |> File.read!()
               |> Jason.decode!()
               |> Map.fetch!("color")

             value = fn path -> get_in(tokens, path ++ ["$value"]) end

             %{
               page: value.(["bg", "page"]),
               surface: value.(["bg", "surface"]),
               border: value.(["border", "default"]),
               text: value.(["text", "primary"]),
               muted: value.(["text", "secondary"]),
               link: value.(["text", "link"]),
               accent: value.(["accent", "default"]),
               on_accent: value.(["text", "on-accent"])
             }
           end).()

  @font "-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,Helvetica,Arial,sans-serif"

  @doc """
  Builds the message for `link` (its `email` and `locale`) carrying the raw `token`.

  The wording follows `link.purpose`: sign-in (066) or add-address (067). The token appears once, in the button URL `https://<host>/auth/email/open?token=<token>`.
  """
  @spec build(EmailSignInLink.t(), String.t()) :: Swoosh.Email.t()
  def build(%EmailSignInLink{} = link, token) when is_binary(token) do
    config = Application.get_env(:fretmonk, Fretmonk.Accounts.EmailSignIn, [])
    url = FretmonkWeb.Endpoint.url() <> "/auth/email/open?token=" <> URI.encode_www_form(token)
    terms_url = FretmonkWeb.Endpoint.url() <> "/terms"
    privacy_url = FretmonkWeb.Endpoint.url() <> "/privacy"

    Gettext.with_locale(FretmonkWeb.Gettext, Languages.gettext_locale(link.locale), fn ->
      texts = texts(link.purpose, config)
      links = %{open: url, terms: terms_url, privacy: privacy_url}

      SwooshEmail.new()
      |> SwooshEmail.to(link.email)
      |> SwooshEmail.from({texts.from_name, from_address(config)})
      |> SwooshEmail.subject(texts.subject)
      |> SwooshEmail.text_body(text_body(texts, links))
      |> SwooshEmail.html_body(html_body(texts, links))
      |> SwooshEmail.put_provider_option(:message_stream, config[:message_stream] || "outbound")
      |> SwooshEmail.put_provider_option(:tag, tag(link.purpose))
      |> SwooshEmail.put_provider_option(:track_opens, false)
      |> SwooshEmail.put_provider_option(:track_links, "None")
    end)
  end

  defp from_address(config),
    do: config[:from_email] || "no-reply@" <> FretmonkWeb.Endpoint.host()

  defp tag(:add_method), do: "sign-in-method"
  defp tag(_purpose), do: "sign-in"

  # The add-address message (spec 067, contracts/email.md § 1) says what the link does and nothing
  # about the account: it reads the same for an address held elsewhere and one that is free.
  defp texts(:add_method, config) do
    %{
      from_name: gettext("sign_in_email.from_name"),
      subject: gettext("sign_in_methods.email.add.subject"),
      heading: gettext("sign_in_methods.email.add.heading"),
      button: gettext("sign_in_methods.email.add.button"),
      validity: gettext("sign_in_email.validity", minutes: ttl_minutes(config)),
      ignore: gettext("sign_in_email.ignore"),
      terms: gettext("sign_in_email.terms"),
      privacy: gettext("sign_in_email.privacy")
    }
  end

  defp texts(_purpose, config) do
    %{
      from_name: gettext("sign_in_email.from_name"),
      subject: gettext("sign_in_email.subject"),
      heading: gettext("sign_in_email.heading"),
      button: gettext("sign_in_email.button"),
      validity: gettext("sign_in_email.validity", minutes: ttl_minutes(config)),
      ignore: gettext("sign_in_email.ignore"),
      terms: gettext("sign_in_email.terms"),
      privacy: gettext("sign_in_email.privacy")
    }
  end

  defp ttl_minutes(config) do
    case config[:link_ttl] do
      {minutes, :minute} -> minutes
      {seconds, :second} -> div(seconds, 60)
      _ -> 15
    end
  end

  defp text_body(texts, links) do
    """
    #{texts.heading}

    #{texts.button}: #{links.open}

    #{texts.validity}
    #{texts.ignore}

    --
    #{texts.from_name}
    #{texts.terms}: #{links.terms}
    #{texts.privacy}: #{links.privacy}
    """
  end

  defp html_body(texts, links) do
    t = @tokens

    """
    <!DOCTYPE html>
    <html>
    <body style="margin:0;padding:24px;background:#{t.page};color:#{t.text};font-family:#{@font};">
    <div style="max-width:480px;margin:0 auto;background:#{t.surface};border:1px solid #{t.border};border-radius:12px;padding:24px;">
    <p style="margin:0 0 24px 0;font-size:18px;line-height:1.4;">#{escape(texts.heading)}</p>
    <p style="margin:0 0 24px 0;"><a href="#{escape(links.open)}" style="display:inline-block;background:#{t.accent};color:#{t.on_accent};padding:12px 20px;border-radius:8px;font-weight:600;text-decoration:none;">#{escape(texts.button)}</a></p>
    <p style="margin:0 0 8px 0;font-size:16px;line-height:1.5;">#{escape(texts.validity)}</p>
    <p style="margin:0 0 24px 0;font-size:14px;line-height:1.5;color:#{t.muted};">#{escape(texts.ignore)}</p>
    <p style="margin:0;font-size:13px;line-height:1.5;color:#{t.muted};">#{escape(texts.from_name)}<br><a href="#{escape(links.terms)}" style="color:#{t.link};">#{escape(texts.terms)}</a> · <a href="#{escape(links.privacy)}" style="color:#{t.link};">#{escape(texts.privacy)}</a></p>
    </div>
    </body>
    </html>
    """
  end

  defp escape(text), do: text |> html_escape() |> safe_to_string()
end
