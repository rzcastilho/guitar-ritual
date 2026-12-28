defmodule FretmonkWeb.StreakCopyTest do
  use ExUnit.Case, async: true

  # contracts/ui-streak.md § 3 (SC-006): the streak copy never scolds.

  @banned %{
    "en" => ~w(lost lose broken break failed fail reset behind risk),
    "pt_BR" => ~w(perdeu perdida perder quebrou quebrada falhou zerou zerada atrasado risco)
  }

  defp entries(locale) do
    "../../priv/gettext/#{locale}/LC_MESSAGES/default.po"
    |> Path.expand(__DIR__)
    |> File.read!()
    |> String.split(~r/\n\n+/)
    |> Enum.filter(&(&1 =~ ~r/^msgid "progress\.streak\./m))
  end

  defp msgstrs(entry) do
    for [_, text] <- Regex.scan(~r/^msgstr(?:\[\d+\])? "(.*)"$/m, entry), do: text
  end

  for {locale, words} <- @banned do
    test "#{locale}: every progress.streak entry avoids the banned words and exclamation marks" do
      entries = entries(unquote(locale))
      assert length(entries) >= 13

      for entry <- entries, text <- msgstrs(entry) do
        assert text != "", "empty translation in: #{entry}"
        refute text =~ "!", "exclamation mark in: #{text}"

        for word <- unquote(words) do
          refute String.downcase(text) =~ ~r/\b#{word}\b/u, "banned #{word} in: #{text}"
        end
      end
    end
  end
end
