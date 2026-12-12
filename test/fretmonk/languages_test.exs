defmodule Fretmonk.LanguagesTest do
  use ExUnit.Case, async: true

  alias Fretmonk.Languages

  test "lists configured languages, source first" do
    assert Languages.codes() == ["pt-BR", "en-US"]
    assert Languages.source().code == "pt-BR"
    assert Languages.default() == "en-US"
  end

  test "supported?/1, gettext_locale/1 and content/1" do
    assert Languages.supported?("en-US")
    refute Languages.supported?("es-ES")
    refute Languages.supported?(nil)
    assert Languages.gettext_locale("pt-BR") == "pt_BR"
    assert Languages.gettext_locale("en-US") == "en"
    assert Languages.content("pt-BR") == "pt"
    assert Languages.fetch!("en-US").native_name == "English"
    assert_raise ArgumentError, fn -> Languages.fetch!("xx") end
  end

  describe "from_accept_language/1" do
    for {header, expected} <- [
          {nil, "en-US"},
          {"", "en-US"},
          {"pt-BR,pt;q=0.9,en;q=0.8", "pt-BR"},
          {"pt-PT", "pt-BR"},
          {"en-GB,en;q=0.9", "en-US"},
          {"es-ES,es;q=0.9", "en-US"},
          {"es, pt;q=0.8, en;q=0.5", "pt-BR"},
          {"en;q=0.4, pt;q=0.6", "pt-BR"},
          {"*", "en-US"},
          {"fr;q=0, *;q=0.5", "en-US"},
          {"PT-br", "pt-BR"},
          {"pt;q=abc, en", "en-US"},
          {"pt;q=0, en;q=0.1", "en-US"},
          {"pt;q=2, en", "en-US"}
        ] do
      test "#{inspect(header)} -> #{expected}" do
        assert Languages.from_accept_language(unquote(header)) == unquote(expected)
      end
    end

    test "truncates a header over 1 KB instead of rejecting it" do
      header = String.duplicate("x", 1100) <> ",pt-BR"
      assert Languages.from_accept_language(header) == "en-US"
      header = "pt-BR," <> String.duplicate(" ", 1100)
      assert Languages.from_accept_language(header) == "pt-BR"
    end

    test "ignores entries after the 20th" do
      others = Enum.map_join(1..20, ",", &"x#{&1}")
      assert Languages.from_accept_language(others <> ",pt-BR") == "en-US"
      assert Languages.from_accept_language("x1,x2," <> "pt-BR") == "pt-BR"
    end
  end
end
