defmodule Fretmonk.Accounts.MethodNoticeEmailTest do
  use ExUnit.Case, async: true

  alias Fretmonk.Accounts.{MethodNoticeEmail, SignInMethodNotice}

  defp notice(attrs \\ %{}) do
    struct!(
      %SignInMethodNotice{
        recipient: "ana@example.com",
        event: :added,
        method_kind: :email,
        method_email: "new@example.com",
        locale: "en-US",
        occurred_at: ~U[2026-12-31 04:20:33Z]
      },
      attrs
    )
  end

  test "addresses the recipient with no display name" do
    email = MethodNoticeEmail.build(notice())
    assert email.to == [{"", "ana@example.com"}]
  end

  test "an added method: subject, method, address and the UTC time in English" do
    email = MethodNoticeEmail.build(notice())

    assert email.subject == "A sign-in method was added to your Fretmonk account"
    assert email.text_body =~ "Email sign-in (new@example.com) was added to your account"
    assert email.text_body =~ "December 31, 2026, 04:20 UTC"
    assert email.html_body =~ "December 31, 2026, 04:20 UTC"
  end

  test "a removed Google method" do
    email =
      MethodNoticeEmail.build(
        notice(%{event: :removed, method_kind: :google, method_email: "g@example.com"})
      )

    assert email.subject == "A sign-in method was removed from your Fretmonk account"
    assert email.text_body =~ "Google sign-in (g@example.com) was removed from your account"
  end

  test "Portuguese uses the account's language and still ends with UTC" do
    email = MethodNoticeEmail.build(notice(%{locale: "pt-BR"}))

    assert email.subject == "Uma forma de entrar foi adicionada à sua conta do Fretmonk"
    assert email.text_body =~ "31 de dezembro de 2026, 04:20 UTC"
  end

  test "Portuguese body names the method, the address and the time, then says what to do" do
    email =
      MethodNoticeEmail.build(
        notice(%{locale: "pt-BR", event: :removed, method_kind: :google, method_email: "g@x.com"})
      )

    assert email.text_body =~ "O acesso por Google (g@x.com) foi removido da sua conta em"
    assert email.text_body =~ "31 de dezembro de 2026, 04:20 UTC"
    assert email.text_body =~ "abra Formas de entrar no menu da conta"
    assert email.html_body =~ "abra Formas de entrar no menu da conta"
  end

  test "the 'not you' sentence is plain text, with no link and no display name" do
    for locale <- ["en-US", "pt-BR"] do
      email = MethodNoticeEmail.build(notice(%{locale: locale}))

      refute email.html_body =~ ~r{<a [^>]*>[^<]*(Sign-in methods|Formas de entrar)}
      assert email.from |> elem(0) == "Fretmonk"
      assert email.to == [{"", "ana@example.com"}]
    end
  end

  test "no exclamation marks, in either language" do
    for locale <- ["en-US", "pt-BR"], event <- [:added, :removed] do
      email = MethodNoticeEmail.build(notice(%{locale: locale, event: event}))
      refute email.subject =~ "!"
      refute email.text_body =~ "!"
    end
  end

  test "carries no link but the terms and the privacy notice" do
    email = MethodNoticeEmail.build(notice())

    urls = Regex.scan(~r{https?://[^\s"<]+}, email.text_body) |> List.flatten()
    assert length(urls) == 2
    assert Enum.any?(urls, &String.ends_with?(&1, "/terms"))
    assert Enum.any?(urls, &String.ends_with?(&1, "/privacy"))

    html_urls = Regex.scan(~r{href="([^"]+)"}, email.html_body) |> Enum.map(&List.last/1)
    assert length(html_urls) == 2
    refute email.text_body =~ "/auth"
    refute email.html_body =~ "/auth"
  end

  test "the two parts carry the same sentences" do
    email = MethodNoticeEmail.build(notice())

    assert email.html_body =~ "Email sign-in (new@example.com) was added to your account"
    assert email.html_body =~ "open Sign-in methods in your account menu"
    assert email.text_body =~ "open Sign-in methods in your account menu"
  end

  test "does not track opens or links and uses the sign-in message stream" do
    email = MethodNoticeEmail.build(notice())

    assert email.provider_options[:track_opens] == false
    assert email.provider_options[:track_links] == "None"
    assert email.provider_options[:message_stream] == "outbound"
    assert email.headers["List-Unsubscribe"] == nil
  end
end
