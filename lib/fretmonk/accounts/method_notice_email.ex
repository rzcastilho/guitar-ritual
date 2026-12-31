defmodule Fretmonk.Accounts.MethodNoticeEmail do
  @moduledoc """
  The change notice (spec 067, contracts/email.md § 2): a text and an HTML part with the same
  content, in the language saved on the notice row.

  It says which method was added or removed, to which address and when (in UTC, always labeled),
  and what to do if the change was not the person's own. It carries no link but the terms and the
  privacy notice: nothing to sign in or act with, no display name, no data of another account
  (FR-030).
  """
  use Gettext, backend: FretmonkWeb.Gettext

  import Phoenix.HTML, only: [html_escape: 1, safe_to_string: 1]

  alias Fretmonk.Accounts.SignInMethodNotice
  alias Fretmonk.Languages
  alias FretmonkWeb.Format
  alias Swoosh.Email, as: SwooshEmail

  @tokens_path Path.expand("../../../docs/system-design/tokens.json", __DIR__)
  @external_resource @tokens_path

  # Email clients do not read CSS variables: the values of the design tokens (dark theme) are read
  # at compile time and written inline, as the sign-in message does.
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
               link: value.(["text", "link"])
             }
           end).()

  @font "-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,Helvetica,Arial,sans-serif"

  @doc "Builds the message of `notice` (its `recipient`, `event`, method, `locale`, `occurred_at`)."
  @spec build(SignInMethodNotice.t()) :: Swoosh.Email.t()
  def build(%SignInMethodNotice{} = notice) do
    config = Application.get_env(:fretmonk, Fretmonk.Accounts.EmailSignIn, [])

    links = %{
      terms: FretmonkWeb.Endpoint.url() <> "/terms",
      privacy: FretmonkWeb.Endpoint.url() <> "/privacy"
    }

    Gettext.with_locale(FretmonkWeb.Gettext, Languages.gettext_locale(notice.locale), fn ->
      texts = texts(notice)

      SwooshEmail.new()
      |> SwooshEmail.to(notice.recipient)
      |> SwooshEmail.from({texts.from_name, from_address(config)})
      |> SwooshEmail.subject(texts.subject)
      |> SwooshEmail.text_body(text_body(texts, links))
      |> SwooshEmail.html_body(html_body(texts, links))
      |> SwooshEmail.put_provider_option(:message_stream, config[:message_stream] || "outbound")
      |> SwooshEmail.put_provider_option(:tag, "sign-in-method")
      |> SwooshEmail.put_provider_option(:track_opens, false)
      |> SwooshEmail.put_provider_option(:track_links, "None")
    end)
  end

  defp from_address(config),
    do: config[:from_email] || "no-reply@" <> FretmonkWeb.Endpoint.host()

  defp texts(%SignInMethodNotice{event: :added} = notice) do
    base(notice)
    |> Map.merge(%{
      subject: gettext("sign_in_methods.notice.subject.added"),
      line: gettext("sign_in_methods.notice.added", line_args(notice))
    })
  end

  defp texts(%SignInMethodNotice{event: :removed} = notice) do
    base(notice)
    |> Map.merge(%{
      subject: gettext("sign_in_methods.notice.subject.removed"),
      line: gettext("sign_in_methods.notice.removed", line_args(notice))
    })
  end

  defp base(_notice) do
    %{
      from_name: gettext("sign_in_email.from_name"),
      not_you: gettext("sign_in_methods.notice.not_you"),
      terms: gettext("sign_in_email.terms"),
      privacy: gettext("sign_in_email.privacy")
    }
  end

  defp line_args(notice) do
    [
      method: method_name(notice.method_kind),
      address: notice.method_email,
      time: Format.utc_datetime(notice.occurred_at, notice.locale)
    ]
  end

  defp method_name(:google), do: gettext("sign_in_methods.method.google")
  defp method_name(:email), do: gettext("sign_in_methods.method.email")

  defp text_body(texts, links) do
    """
    #{texts.line}

    #{texts.not_you}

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
    <p style="margin:0 0 24px 0;font-size:18px;line-height:1.4;">#{escape(texts.line)}</p>
    <p style="margin:0 0 24px 0;font-size:14px;line-height:1.5;color:#{t.muted};">#{escape(texts.not_you)}</p>
    <p style="margin:0;font-size:13px;line-height:1.5;color:#{t.muted};">#{escape(texts.from_name)}<br><a href="#{escape(links.terms)}" style="color:#{t.link};">#{escape(texts.terms)}</a> · <a href="#{escape(links.privacy)}" style="color:#{t.link};">#{escape(texts.privacy)}</a></p>
    </div>
    </body>
    </html>
    """
  end

  defp escape(text), do: text |> html_escape() |> safe_to_string()
end
