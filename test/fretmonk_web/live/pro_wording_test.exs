defmodule FretmonkWeb.ProWordingTest do
  @moduledoc """
  Every Pro explanation and refusal explains what the tool is or what to do, and never sells it
  (feature 069, FR-004, FR-020): no price, no currency, no purchase or trial wording, no link, and
  every message exists in both languages.
  """
  use ExUnit.Case, async: true

  @locales %{"en" => "en-US", "pt_BR" => "pt-BR"}
  @forbidden ~r/\$|€|£|R\$|https?:|www\.|<a\b|\bbuy\b|\bpurchas|\btrial\b|\bprice\b|\bsubscri|\bupgrade\b|\bcomprar\b|\bcompre\b|\bcompra\b|\bassin(ar|e|atura)\b|\bpre[çc]o\b|\bgr[áa]tis\b|\bteste\b|\bavalia[çc][ãa]o\b/iu

  defp client_catalog(locale) do
    "assets/js/i18n/locales/#{@locales[locale]}.json"
    |> File.read!()
    |> Jason.decode!()
    |> Enum.filter(fn {key, _} -> String.starts_with?(key, "pro.") end)
    |> Map.new()
  end

  defp gettext_catalog(locale) do
    "priv/gettext/#{locale}/LC_MESSAGES/pro.po"
    |> File.read!()
    |> then(&Regex.scan(~r/^msgid "(pro\.[^"]+)"\nmsgstr "((?:[^"\\]|\\.)*)"/m, &1))
    |> Map.new(fn [_, id, text] -> {id, text} end)
  end

  test "the client catalog has the same pro.* keys in both languages" do
    assert client_catalog("en") |> Map.keys() |> Enum.sort() ==
             client_catalog("pt_BR") |> Map.keys() |> Enum.sort()

    assert map_size(client_catalog("en")) >= 11
  end

  test "the pro Gettext domain has the same messages in both languages, none empty" do
    en = gettext_catalog("en")
    pt = gettext_catalog("pt_BR")

    assert Map.keys(en) |> Enum.sort() == Map.keys(pt) |> Enum.sort()
    assert map_size(en) >= 6

    for catalog <- [en, pt], {id, text} <- catalog do
      assert text != "", "#{id} is empty"
    end
  end

  test "no Pro string names a price, a purchase, a trial or a link" do
    for locale <- Map.keys(@locales),
        {key, text} <- Map.merge(client_catalog(locale), gettext_catalog(locale)) do
      refute Regex.match?(@forbidden, text), "#{locale} #{key}: #{inspect(text)}"
    end
  end
end
