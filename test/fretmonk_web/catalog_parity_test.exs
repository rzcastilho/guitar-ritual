defmodule FretmonkWeb.CatalogParityTest do
  # FR-005: every configured language ships every string, so the runtime fallback is never needed.
  use ExUnit.Case, async: true

  alias Expo.Message
  alias Fretmonk.Languages

  @gettext_dir Path.expand("../../priv/gettext", __DIR__)
  @locales_dir Path.expand("../../assets/js/i18n/locales", __DIR__)

  for domain <- ~w(default errors), %{code: code, gettext: locale} <- Languages.all() do
    test "#{domain}.po of #{code} translates every msgid of the template" do
      template = Expo.PO.parse_file!(Path.join(@gettext_dir, "#{unquote(domain)}.pot"))

      po =
        Expo.PO.parse_file!(
          Path.join([@gettext_dir, unquote(locale), "LC_MESSAGES", "#{unquote(domain)}.po"])
        )

      translated =
        for %Message.Singular{msgid: id, msgstr: str} <- po.messages,
            IO.iodata_to_binary(str) |> String.trim() != "",
            into: MapSet.new(),
            do: {IO.iodata_to_binary(id)}

      translated_plural =
        for %Message.Plural{msgid: id, msgstr: forms} <- po.messages,
            forms |> Map.values() |> Enum.all?(&(IO.iodata_to_binary(&1) |> String.trim() != "")),
            into: MapSet.new(),
            do: {IO.iodata_to_binary(id)}

      missing =
        for %mod{msgid: id} <- template.messages,
            mod in [Message.Singular, Message.Plural],
            key = {IO.iodata_to_binary(id)},
            not MapSet.member?(translated, key) and not MapSet.member?(translated_plural, key),
            do: elem(key, 0)

      assert missing == [], "#{unquote(code)} #{unquote(domain)} lacks: #{inspect(missing)}"
    end
  end

  test "every configured language has a client catalog" do
    for %{code: code} <- Languages.all() do
      assert File.exists?(Path.join(@locales_dir, "#{code}.json")), "missing locales/#{code}.json"
    end
  end

  test "note names and interval labels are identical in every language (R-08)" do
    notes =
      for %{code: code} <- Languages.all() do
        notes =
          [@locales_dir, "#{code}.json"]
          |> Path.join()
          |> File.read!()
          |> Jason.decode!()
          |> Map.filter(fn {key, _} -> String.starts_with?(key, "fretboard.note.") end)

        {code, notes}
      end

    assert [{_, reference} | rest] = notes
    assert map_size(reference) == 17
    for {code, other} <- rest, do: assert(other == reference, "#{code} notes differ")

    # The interval labels come from the shared formulas file, so no language can differ.
    labels =
      Path.expand("../../assets/js/music/formulas.json", __DIR__)
      |> File.read!()
      |> Jason.decode!()
      |> Map.fetch!("labels")

    assert length(labels) == 12
    assert Enum.all?(labels, &Regex.match?(~r/^[♭♯]?\d$/u, &1))
  end
end
