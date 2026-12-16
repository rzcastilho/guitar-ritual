defmodule FretmonkWeb.PageTitlesTest do
  # H2 / FR-002: every page title key used in the code is translated in every shipped language,
  # so no screen shows a raw `page_title.*` id in the browser tab.
  use ExUnit.Case, async: true

  alias Expo.Message
  alias Fretmonk.Languages

  @root Path.expand("../..", __DIR__)

  defp used_keys do
    Path.wildcard(Path.join(@root, "lib/**/*.{ex,heex}"))
    |> Enum.flat_map(fn file ->
      # `dgettext("errors", …)` titles belong to the errors domain, which has its own parity test.
      File.read!(file)
      |> String.replace(~r/dgettext\("errors",\s*"page_title\.[a-z0-9_]+"/, "")
      |> then(&Regex.scan(~r/"(page_title\.[a-z0-9_]+)"/, &1, capture: :all_but_first))
    end)
    |> List.flatten()
    |> Enum.uniq()
    |> Enum.sort()
  end

  defp translated(locale) do
    po = Expo.PO.parse_file!(Path.join([@root, "priv/gettext", locale, "LC_MESSAGES/default.po"]))

    for %Message.Singular{msgid: id, msgstr: str} <- po.messages,
        String.trim(IO.iodata_to_binary(str)) != "",
        into: MapSet.new(),
        do: IO.iodata_to_binary(id)
  end

  test "the code uses page title keys" do
    assert used_keys() != []
  end

  for %{code: code, gettext: locale} <- Languages.all() do
    test "every page_title key has a #{code} translation" do
      have = translated(unquote(locale))
      missing = Enum.reject(used_keys(), &MapSet.member?(have, &1))

      assert missing == [], "#{unquote(code)} lacks page titles: #{inspect(missing)}"
    end
  end
end
