defmodule Fretmonk.Reminders.EmailTest do
  use Fretmonk.DataCase, async: true

  alias Fretmonk.Reminders.{Email, Settings}

  import Fretmonk.AccountsFixtures, only: [user_fixture: 1]

  @url "https://fretmonk.test/reminders/off/TOKEN"

  defp summary(plans \\ [%{name: "Warm up", blocks: 3, minutes: 45}]) do
    %{
      plans: plans,
      blocks: plans |> Enum.map(& &1.blocks) |> Enum.sum(),
      minutes: plans |> Enum.map(& &1.minutes) |> Enum.sum()
    }
  end

  defp build(user, summary), do: Email.build(user, %Settings{}, summary, @url)

  test "English: names the plan, blocks and minutes, with the practice button" do
    user = user_fixture(%{locale: "en-US"})
    email = build(user, summary())

    assert email.subject == "Your practice for today"
    assert email.text_body =~ "Warm up"
    assert email.text_body =~ "3 blocks · 45 min"
    assert email.html_body =~ "3 blocks · 45 min"
    assert email.html_body =~ ~s(href="#{FretmonkWeb.Endpoint.url()}/practice")
    assert email.text_body =~ FretmonkWeb.Endpoint.url() <> "/practice"
  end

  test "Portuguese follows the account locale" do
    email = build(user_fixture(%{locale: "pt-BR"}), summary())

    assert email.subject == "Sua prática de hoje"
    assert email.text_body =~ "3 blocos · 45 min"
  end

  test "one block is singular and long totals use hours" do
    user = user_fixture(%{locale: "en-US"})

    assert build(user, summary([%{name: "A", blocks: 1, minutes: 5}])).text_body =~
             "1 block · 5 min"

    assert build(user, summary([%{name: "A", blocks: 4, minutes: 65}])).text_body =~
             "4 blocks · 1h 05"
  end

  test "several plans are listed in the order given" do
    user = user_fixture(%{locale: "en-US"})

    plans = [
      %{name: "First plan", blocks: 1, minutes: 10},
      %{name: "Second plan", blocks: 2, minutes: 20}
    ]

    email = build(user, summary(plans))
    assert email.text_body =~ ~r/First plan.*Second plan/s
    assert email.text_body =~ "3 blocks · 30 min"
  end

  test "plan names are escaped in HTML and truncated at 60 characters" do
    user = user_fixture(%{locale: "en-US"})
    long = String.duplicate("x", 80)
    email = build(user, summary([%{name: "<b>Hi</b> & #{long}", blocks: 1, minutes: 5}]))

    assert email.html_body =~ "&lt;b&gt;Hi&lt;/b&gt;"
    refute email.html_body =~ "<b>Hi</b>"
    assert email.html_body =~ "…"
    refute email.text_body =~ long
    assert email.text_body =~ "…"
  end

  test "headers, recipient and Postmark options" do
    user = user_fixture(%{locale: "en-US"})
    email = build(user, summary())

    assert email.headers["List-Unsubscribe"] == "<#{@url}>"
    assert email.headers["List-Unsubscribe-Post"] == "List-Unsubscribe=One-Click"
    assert email.to == [{"", user.email}]
    assert email.provider_options.tag == "reminder"
    assert email.provider_options.track_opens == false
    assert email.provider_options.track_links == "None"
    assert email.provider_options.message_stream == "reminders"
    assert email.text_body =~ @url
    assert email.html_body =~ @url
  end

  test "carries no tracking pixel, image or exercise content" do
    email = build(user_fixture(%{locale: "en-US"}), summary())

    refute email.html_body =~ "<img"
    refute email.html_body =~ "<script"
  end
end
