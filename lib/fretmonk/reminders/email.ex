defmodule Fretmonk.Reminders.Email do
  @moduledoc """
  The reminder email (contracts/email.md): a text and an HTML part with the same content, in the
  language the account has at sending time.

  It carries the active plans of the day, the totals of the day, a button to today's practice and
  the turn-off link. It never carries exercises, notes, tempos, streaks, tier text or tracking.
  """
  use Gettext, backend: FretmonkWeb.Gettext

  import Phoenix.HTML, only: [html_escape: 1, safe_to_string: 1]

  alias Fretmonk.Languages
  alias FretmonkWeb.Duration
  alias Swoosh.Email, as: SwooshEmail

  @tokens_path Path.expand("../../../docs/system-design/tokens.json", __DIR__)
  @external_resource @tokens_path

  # Email clients do not read CSS variables: the values of the design tokens (dark theme) are read
  # at compile time and written inline.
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

  @max_name 60
  @font "-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,Helvetica,Arial,sans-serif"

  @doc """
  Builds the email for `user` from the eligibility `summary` (`%{plans, blocks, minutes}`) and
  the personal turn-off link `unsubscribe_url`. The text is rendered in `user.locale`.
  """
  @spec build(Fretmonk.Accounts.User.t(), map(), map(), String.t()) :: Swoosh.Email.t()
  def build(user, _settings, summary, unsubscribe_url) do
    config = Application.get_env(:fretmonk, Fretmonk.Reminders, [])
    practice_url = FretmonkWeb.Endpoint.url() <> "/practice"

    Gettext.with_locale(FretmonkWeb.Gettext, Languages.gettext_locale(user.locale), fn ->
      texts = texts(summary)

      SwooshEmail.new()
      |> SwooshEmail.to(user.email)
      |> SwooshEmail.from({texts.from_name, from_address(config)})
      |> SwooshEmail.subject(texts.subject)
      |> SwooshEmail.header("List-Unsubscribe", "<#{unsubscribe_url}>")
      |> SwooshEmail.header("List-Unsubscribe-Post", "List-Unsubscribe=One-Click")
      |> SwooshEmail.text_body(text_body(texts, summary, practice_url, unsubscribe_url))
      |> SwooshEmail.html_body(html_body(texts, summary, practice_url, unsubscribe_url))
      |> SwooshEmail.put_provider_option(:message_stream, config[:message_stream] || "reminders")
      |> SwooshEmail.put_provider_option(:tag, "reminder")
      |> SwooshEmail.put_provider_option(:track_opens, false)
      |> SwooshEmail.put_provider_option(:track_links, "None")
    end)
  end

  defp from_address(config),
    do: config[:from_email] || "reminders@" <> FretmonkWeb.Endpoint.host()

  defp texts(summary) do
    %{
      from_name: gettext("reminders.email.from_name"),
      subject: gettext("reminders.email.subject"),
      intro: gettext("reminders.email.intro"),
      plans_heading: gettext("reminders.email.plans_heading"),
      totals:
        gettext("reminders.email.totals",
          blocks:
            ngettext(
              "reminders.email.blocks.one",
              "reminders.email.blocks.other",
              summary.blocks,
              count: summary.blocks
            ),
          duration: Duration.format_total(summary.minutes)
        ),
      open: gettext("reminders.email.open"),
      why: gettext("reminders.email.why"),
      off: gettext("reminders.email.off")
    }
  end

  defp plan_names(summary), do: Enum.map(summary.plans, &truncate(&1.name))

  defp truncate(name) do
    if String.length(name) > @max_name,
      do: String.slice(name, 0, @max_name - 1) <> "…",
      else: name
  end

  defp text_body(texts, summary, practice_url, unsubscribe_url) do
    plans = summary |> plan_names() |> Enum.map_join("\n", &"- #{&1}")

    """
    #{texts.intro}

    #{texts.plans_heading}
    #{plans}

    #{texts.totals}

    #{texts.open}: #{practice_url}

    --
    #{texts.why}
    #{texts.off}: #{unsubscribe_url}
    """
  end

  defp html_body(texts, summary, practice_url, unsubscribe_url) do
    t = @tokens

    plans =
      summary
      |> plan_names()
      |> Enum.map_join("", fn name ->
        ~s(<li style="margin:0 0 4px 0;">#{escape(name)}</li>)
      end)

    """
    <!DOCTYPE html>
    <html>
    <body style="margin:0;padding:24px;background:#{t.page};color:#{t.text};font-family:#{@font};">
    <div style="max-width:480px;margin:0 auto;background:#{t.surface};border:1px solid #{t.border};border-radius:12px;padding:24px;">
    <p style="margin:0 0 16px 0;font-size:18px;line-height:1.4;">#{escape(texts.intro)}</p>
    <p style="margin:0 0 8px 0;font-size:14px;color:#{t.muted};">#{escape(texts.plans_heading)}</p>
    <ul style="margin:0 0 16px 0;padding-left:20px;font-size:16px;line-height:1.5;">#{plans}</ul>
    <p style="margin:0 0 24px 0;font-size:16px;font-weight:600;">#{escape(texts.totals)}</p>
    <p style="margin:0 0 24px 0;"><a href="#{escape(practice_url)}" style="display:inline-block;background:#{t.accent};color:#{t.on_accent};padding:12px 20px;border-radius:8px;font-weight:600;text-decoration:none;">#{escape(texts.open)}</a></p>
    <p style="margin:0;font-size:13px;line-height:1.5;color:#{t.muted};">#{escape(texts.why)}<br><a href="#{escape(unsubscribe_url)}" style="color:#{t.link};">#{escape(texts.off)}</a></p>
    </div>
    </body>
    </html>
    """
  end

  defp escape(text), do: text |> html_escape() |> safe_to_string()
end
