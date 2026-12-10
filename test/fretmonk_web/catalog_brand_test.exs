defmodule FretmonkWeb.CatalogBrandTest do
  use ExUnit.Case, async: true

  # contracts/brand-symbol.md § 4

  @catalogs for locale <- ~w(en pt_BR),
                do:
                  {locale,
                   Path.expand("../../priv/gettext/#{locale}/LC_MESSAGES/default.po", __DIR__)}

  defp msgstrs(path) do
    path
    |> File.read!()
    |> String.split("\n")
    |> Enum.filter(&String.starts_with?(&1, "msgstr"))
  end

  for {locale, path} <- @catalogs do
    test "#{locale}: no msgstr names the old product or a wrong case form" do
      for line <- msgstrs(unquote(path)) do
        refute line =~ ~r/guitar.?ritual/i, "old name in: #{line}"
        refute line =~ "FretMonk"
        refute line =~ "Fret Monk"
        refute line =~ "FRETMONK"
      end
    end
  end

  test "app.name is Fretmonk in both locales" do
    for locale <- ~w(en pt_BR) do
      assert Gettext.with_locale(FretmonkWeb.Gettext, locale, fn ->
               Gettext.gettext(FretmonkWeb.Gettext, "app.name")
             end) == "Fretmonk"
    end
  end
end
