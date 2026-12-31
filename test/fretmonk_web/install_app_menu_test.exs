defmodule FretmonkWeb.InstallAppMenuTest do
  use FretmonkWeb.ConnCase, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]

  alias Fretmonk.Accounts.Scope
  alias Fretmonk.Accounts.User
  alias Fretmonk.Languages
  alias FretmonkWeb.AccountMenu

  defp menu(locale) do
    scope = %Scope{
      user: %User{id: Ecto.UUID.generate(), email: "a@example.test", name: "A", locale: locale}
    }

    Gettext.with_locale(FretmonkWeb.Gettext, Languages.gettext_locale(locale), fn ->
      render_component(&AccountMenu.account_menu/1, current_scope: scope)
    end)
    |> LazyHTML.from_fragment()
  end

  defp count(doc, selector), do: doc |> LazyHTML.query(selector) |> Enum.count()

  defp text(doc, selector), do: doc |> LazyHTML.query(selector) |> LazyHTML.text()

  test "the entry sits after Sign-in methods and before Export my data" do
    ids = menu("en-US") |> LazyHTML.query("#account-menu-panel [id]") |> LazyHTML.attribute("id")

    install = Enum.find_index(ids, &(&1 == "account-install"))
    assert install
    assert Enum.at(ids, install - 1) == "account-sign-in-methods-link"
    assert "account-export-link" in ids
    assert Enum.find_index(ids, &(&1 == "account-export-link")) > install
  end

  test "the entry is hidden until the hook decides, and the hook owns no ignored DOM" do
    doc = menu("en-US")

    assert count(doc, "#account-install[hidden][phx-hook='InstallApp']") == 1
    assert count(doc, "#account-install[phx-update]") == 0
    assert count(doc, "#account-install [phx-update]") == 0
  end

  test "the button names the panel and starts collapsed" do
    doc = menu("en-US")

    assert count(
             doc,
             "#account-install > button#account-install-button[type='button'][aria-expanded='false'][aria-controls='account-install-help']"
           ) == 1

    assert count(doc, "#account-install-help[hidden]") == 1
  end

  test "the panel has an ordered list of three steps and the other-browser sentence" do
    doc = menu("en-US")

    assert count(doc, "#account-install-help > ol > li") == 3
    assert count(doc, "#account-install-help > p") == 1
  end

  test "the texts come in English and in Portuguese" do
    en = menu("en-US")
    assert text(en, "#account-install-button") =~ "Install app"
    assert text(en, "#account-install-help") =~ "Add to Home Screen"

    pt = menu("pt-BR")
    assert text(pt, "#account-install-button") =~ "Instalar o app"
    assert text(pt, "#account-install-help") =~ "Adicionar à Tela de Início"
  end
end
