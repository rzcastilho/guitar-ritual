defmodule FretmonkWeb.LanguageSwitchTest do
  use FretmonkWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias Fretmonk.Exercises.FaultInjection
  alias Fretmonk.Repo

  setup %{conn: conn} do
    user = user_fixture()
    %{conn: log_in_user(conn, user), user: user}
  end

  describe "control" do
    test "renders one option per language, named in its own language", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/plan")

      assert has_element?(
               view,
               "#account-menu-panel #language-control[phx-hook=LanguageControl][phx-update=ignore][role=group][aria-labelledby=language-control-label]"
             )

      assert has_element?(view, "#language-control-label")
      assert has_element?(view, "#language-save-status")
      assert has_element?(view, "#language-announcement[aria-live=polite]")

      assert has_element?(
               view,
               "#language-option-pt-BR[lang=pt-BR][aria-pressed=true]",
               "Português"
             )

      assert has_element?(
               view,
               "#language-option-en-US[lang=en-US][aria-pressed=false]",
               "English"
             )
    end

    test "presses the stored language", %{conn: conn, user: user} do
      {:ok, _} = Fretmonk.Accounts.update_locale(scope(user), "en-US")
      {:ok, view, _html} = live(conn, "/plan")

      assert has_element?(view, "#language-option-en-US[aria-pressed=true]")
      assert has_element?(view, "#language-option-pt-BR[aria-pressed=false]")
    end

    test "is absent when signed out" do
      conn = get(build_conn(), "/")
      refute html_response(conn, 200) =~ "language-control"
    end
  end

  describe "language:set" do
    test "stores the language, replies ok and updates the account", %{conn: conn, user: user} do
      {:ok, view, _html} = live(conn, "/plan")

      render_hook(view, "language:set", %{"language" => "en-US", "seq" => 1})
      assert_reply(view, %{ok: true, language: "en-US", seq: 1})
      assert Repo.reload!(user).locale == "en-US"
    end

    test "the same language as stored replies ok without a write", %{conn: conn, user: user} do
      {:ok, view, _html} = live(conn, "/plan")

      render_hook(view, "language:set", %{"language" => "pt-BR", "seq" => 2})
      assert_reply(view, %{ok: true, language: "pt-BR", seq: 2})
      assert Repo.reload!(user).locale == "pt-BR"
    end

    test "an invalid code replies not ok and writes nothing", %{conn: conn, user: user} do
      {:ok, view, _html} = live(conn, "/plan")

      for {bad, seq} <- [{"xx-YY", 3}, {nil, 4}, {42, 5}] do
        render_hook(view, "language:set", %{"language" => bad, "seq" => seq})
        assert_reply(view, %{ok: false, seq: ^seq})
      end

      assert Repo.reload!(user).locale == "pt-BR"
    end

    test "the armed :locale_save fault replies not ok once and writes nothing", %{
      conn: conn,
      user: user
    } do
      {:ok, view, _html} = live(conn, "/plan")

      FaultInjection.fail_next!(:locale_save, user.id)
      render_hook(view, "language:set", %{"language" => "en-US", "seq" => 7})
      assert_reply(view, %{ok: false, seq: 7})
      assert Repo.reload!(user).locale == "pt-BR"

      render_hook(view, "language:set", %{"language" => "en-US", "seq" => 8})
      assert_reply(view, %{ok: true, language: "en-US", seq: 8})
    end

    test "the next mount renders in the stored language", %{conn: conn, user: user} do
      {:ok, view, _html} = live(conn, "/plan")
      render_hook(view, "language:set", %{"language" => "en-US", "seq" => 1})
      assert_reply(view, %{ok: true})
      assert Repo.reload!(user).locale == "en-US"

      {:ok, view, _html} = live(conn, "/plan")
      assert has_element?(view, "#language-option-en-US[aria-pressed=true]")
      assert has_element?(view, "#language-control-label", "Language")
    end
  end

  defp scope(user), do: %Fretmonk.Accounts.Scope{user: user, session_id: Ecto.UUID.generate()}
end
