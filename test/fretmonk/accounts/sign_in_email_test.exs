defmodule Fretmonk.Accounts.SignInEmailTest do
  use ExUnit.Case, async: true

  alias Fretmonk.Accounts.EmailSignInLink
  alias Fretmonk.Accounts.SignInEmail

  @token "tok_ABC-123_xyz"

  defp link(attrs \\ []) do
    struct!(
      %EmailSignInLink{
        email: "ana@example.com",
        locale: "en-US",
        device_hash: <<1>>,
        inserted_at: ~U[2026-12-31 10:00:00Z],
        expires_at: ~U[2026-12-31 10:15:00Z]
      },
      attrs
    )
  end

  defp hrefs(html) do
    ~r/href="([^"]*)"/ |> Regex.scan(html, capture: :all_but_first) |> List.flatten()
  end

  defp open_url, do: FretmonkWeb.Endpoint.url() <> "/auth/email/open?token=" <> @token

  test "goes to the normalized address, with no display name" do
    email = SignInEmail.build(link(), @token)

    assert email.to == [{"", "ana@example.com"}]
  end

  test "the sender and the Postmark options come from the configuration" do
    email = SignInEmail.build(link(), @token)

    assert email.from == {"Fretmonk", "no-reply@localhost"}
    assert email.provider_options.message_stream == "outbound"
    assert email.provider_options.track_opens == false
    assert email.provider_options.track_links == "None"
  end

  test "is not a reminder: no List-Unsubscribe header" do
    email = SignInEmail.build(link(), @token)

    refute Map.has_key?(email.headers, "List-Unsubscribe")
    refute Map.has_key?(email.headers, "List-Unsubscribe-Post")
  end

  test "has one button link, to the open page with the token" do
    email = SignInEmail.build(link(), @token)

    assert open_url() in hrefs(email.html_body)
    assert Enum.count(hrefs(email.html_body), &String.contains?(&1, "/auth/email/open")) == 1
    assert email.text_body =~ open_url()
    assert email.html_body =~ "display:inline-block"
  end

  test "terms and privacy are the only other links" do
    email = SignInEmail.build(link(), @token)
    base = FretmonkWeb.Endpoint.url()

    assert Enum.sort(hrefs(email.html_body)) ==
             Enum.sort([open_url(), base <> "/terms", base <> "/privacy"])

    urls = ~r{https?://\S+} |> Regex.scan(email.text_body) |> List.flatten() |> Enum.sort()
    assert urls == Enum.sort([open_url(), base <> "/terms", base <> "/privacy"])
  end

  test "says the link works once for 15 minutes and may be ignored (en-US)" do
    email = SignInEmail.build(link(), @token)

    for body <- [email.html_body, email.text_body] do
      assert body =~ "This link works once, for 15 minutes."
      assert body =~ "If you did not ask for it, you can ignore this message."
    end

    assert email.subject == "Your Fretmonk sign-in link"
  end

  test "is written in pt-BR for a pt-BR link" do
    email = SignInEmail.build(link(locale: "pt-BR"), @token)

    for body <- [email.html_body, email.text_body] do
      assert body =~ "Este link funciona uma vez, por 15 minutos."
      assert body =~ "pode ignorar esta mensagem"
      refute body =~ "This link works"
    end

    assert email.subject == "Seu link de acesso ao Fretmonk"
  end

  test "the HTML and the text carry the same sentences" do
    for locale <- ["en-US", "pt-BR"] do
      email = SignInEmail.build(link(locale: locale), @token)

      for sentence <- sentences(email.html_body) do
        assert email.text_body =~ sentence
      end
    end
  end

  test "the structure is the same for any address" do
    a = SignInEmail.build(link(email: "ana@example.com"), @token)
    b = SignInEmail.build(link(email: "someone.else@example.org"), @token)

    assert a.html_body == b.html_body
    assert a.text_body == b.text_body
    assert a.subject == b.subject
    refute a.html_body =~ "ana@example.com"
    refute a.text_body =~ "ana@example.com"
  end

  test "has no exclamation mark" do
    for locale <- ["en-US", "pt-BR"] do
      email = SignInEmail.build(link(locale: locale), @token)

      refute email.subject =~ "!"
      # The only "!" allowed in the HTML is the one of `<!DOCTYPE`
      refute String.replace(email.html_body, "<!DOCTYPE", "") =~ "!"
      refute email.text_body =~ "!"
    end
  end

  # The visible sentences of the HTML body: the text of each element, without tags.
  defp sentences(html) do
    html
    |> String.replace(~r/<[^>]*>/, "\n")
    |> String.split("\n")
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 in ["", "·"]))
  end

  describe "an add-address link (purpose :add_method)" do
    defp add_link(attrs \\ []),
      do:
        link(
          Keyword.merge(
            [purpose: :add_method, user_id: Ecto.UUID.generate(), device_hash: nil],
            attrs
          )
        )

    test "uses the add-address wording, not the sign-in wording" do
      add = SignInEmail.build(add_link(), @token)
      sign_in = SignInEmail.build(link(), @token)

      assert add.subject == "Add this address to Fretmonk"
      refute add.subject == sign_in.subject
      assert add.text_body =~ "Add this address as a way to sign in"
      assert add.html_body =~ "Add this address</a>"
      refute add.text_body =~ sign_in.subject
    end

    test "has one button link to the open page, the 15-minute sentence and the usual footer" do
      email = SignInEmail.build(add_link(), @token)

      assert open_url() in hrefs(email.html_body)
      assert Enum.count(hrefs(email.html_body), &String.contains?(&1, "/auth/email/open")) == 1
      assert email.text_body =~ open_url()
      assert email.text_body =~ "This link works once, for 15 minutes."
      assert email.text_body =~ "you can ignore this message"

      assert Enum.sort(hrefs(email.html_body)) ==
               Enum.sort([
                 open_url(),
                 FretmonkWeb.Endpoint.url() <> "/terms",
                 FretmonkWeb.Endpoint.url() <> "/privacy"
               ])
    end

    test "carries no display name and no account information" do
      email = SignInEmail.build(add_link(user_id: "11111111-2222-3333-4444-555555555555"), @token)

      assert email.to == [{"", "ana@example.com"}]
      refute email.text_body =~ "11111111-2222"
      refute email.html_body =~ "11111111-2222"
    end

    test "is identical whatever the address, apart from the recipient" do
      held = SignInEmail.build(add_link(email: "held@example.com"), @token)
      free = SignInEmail.build(add_link(email: "free@example.com"), @token)

      assert held.subject == free.subject
      assert held.text_body == free.text_body
      assert held.html_body == free.html_body
    end

    test "is written in the language saved on the link" do
      email = SignInEmail.build(add_link(locale: "pt-BR"), @token)

      assert email.subject == "Adicionar este endereço ao Fretmonk"
      assert email.text_body =~ "Adicionar este endereço"
    end

    test "has no exclamation mark" do
      for locale <- ["en-US", "pt-BR"] do
        email = SignInEmail.build(add_link(locale: locale), @token)
        refute email.subject =~ "!"
        refute email.text_body =~ "!"
      end
    end
  end
end
