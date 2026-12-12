defmodule FretmonkWeb.LanguageStubTest do
  @moduledoc """
  A third language needs only catalogs and one entry in the language list (FR-005): the
  stub `es-ES` is added to the list at runtime and touches no production file.
  """
  # async: false: the language list is global application config.
  use FretmonkWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias Fretmonk.{Languages, Repo}

  setup %{conn: conn} do
    original = Application.fetch_env!(:fretmonk, :languages)

    Application.put_env(
      :fretmonk,
      :languages,
      original ++ [%{code: "es-ES", gettext: "es_ES", content: "es", native_name: "Español"}]
    )

    on_exit(fn -> Application.put_env(:fretmonk, :languages, original) end)

    user = user_fixture()
    %{conn: log_in_user(conn, user), user: user}
  end

  test "detects the language from the browser" do
    assert Languages.from_accept_language("es-ES,es;q=0.9") == "es-ES"
    assert Languages.from_accept_language("fr") == Languages.default()
  end

  test "the account menu offers a third option", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/plan")

    assert has_element?(view, "#language-option-pt-BR")
    assert has_element?(view, "#language-option-en-US")
    assert has_element?(view, "#language-option-es-ES[lang=es-ES]", "Español")
  end

  test "language:set saves it and the next page declares it", %{conn: conn, user: user} do
    {:ok, view, _html} = live(conn, "/plan")

    render_hook(view, "language:set", %{"language" => "es-ES", "seq" => 1})
    assert_reply(view, %{ok: true, language: "es-ES", seq: 1})
    assert Repo.reload!(user).locale == "es-ES"

    {:ok, view, html} = live(conn, "/plan")

    assert html |> LazyHTML.from_document() |> LazyHTML.query("html[lang=es-ES]") |> Enum.count() ==
             1

    assert has_element?(view, "#language-option-es-ES[aria-pressed=true]")
  end
end
