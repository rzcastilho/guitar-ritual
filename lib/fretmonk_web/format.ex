defmodule FretmonkWeb.Format do
  @moduledoc """
  The server's one formatter for decimals and ordinals (constitution VIII, rule 3).

  Separators and ordinal forms come from the catalog, so a language needs only its own texts.
  The client twin is `formatDecimal` / `formatOrdinal` in `assets/js/i18n/format.ts`; both read
  the same keys (`format.decimal.*`, `format.ordinal.*`) and give the same text.
  """
  use Gettext, backend: FretmonkWeb.Gettext

  @doc """
  A decimal number with exactly `digits` fraction digits, the language's separators and
  grouping.

      iex> FretmonkWeb.Format.decimal(81.5, 1)
      "81.5"
  """
  @spec decimal(number(), non_neg_integer()) :: String.t()
  def decimal(number, digits) when is_number(number) and is_integer(digits) and digits >= 0 do
    fixed = :erlang.float_to_binary(number / 1, decimals: digits)

    {sign, unsigned} =
      if String.starts_with?(fixed, "-"),
        do: {"-", String.slice(fixed, 1..-1//1)},
        else: {"", fixed}

    [whole | fraction] = String.split(unsigned, ".")

    grouped = group(whole, gettext("format.decimal.group"))

    case fraction do
      [] -> sign <> grouped
      [fraction] -> sign <> grouped <> gettext("format.decimal.separator") <> fraction
    end
  end

  @doc """
  An ordinal number: "3rd" in English, "3ª" in Portuguese.

      iex> FretmonkWeb.Format.ordinal(3)
      "3rd"
  """
  @spec ordinal(non_neg_integer()) :: String.t()
  def ordinal(n) when is_integer(n) and n >= 0 do
    case ordinal_category(n, Gettext.get_locale(FretmonkWeb.Gettext)) do
      :one -> gettext("format.ordinal.one", count: n)
      :two -> gettext("format.ordinal.two", count: n)
      :few -> gettext("format.ordinal.few", count: n)
      :other -> gettext("format.ordinal.other", count: n)
    end
  end

  # CLDR ordinal categories; only English distinguishes them, every other language is `other`
  # (Portuguese writes "3ª" for all).
  defp ordinal_category(n, "en" <> _) do
    cond do
      rem(n, 10) == 1 and rem(n, 100) != 11 -> :one
      rem(n, 10) == 2 and rem(n, 100) != 12 -> :two
      rem(n, 10) == 3 and rem(n, 100) != 13 -> :few
      true -> :other
    end
  end

  defp ordinal_category(_n, _locale), do: :other

  defp group(digits, separator) do
    digits
    |> String.reverse()
    |> String.graphemes()
    |> Enum.chunk_every(3)
    |> Enum.map(&Enum.join/1)
    |> Enum.join(separator)
    |> String.reverse()
  end
end
