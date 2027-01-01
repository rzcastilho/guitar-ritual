defmodule FretmonkWeb.Format do
  @moduledoc """
  The server's one formatter for decimals, ordinals and dates (constitution VIII, rule 3).

  Separators and ordinal forms come from the catalog, so a language needs only its own texts.
  The client twin is `formatDecimal` / `formatOrdinal` in `assets/js/i18n/format.ts`; both read
  the same keys (`format.decimal.*`, `format.ordinal.*`) and give the same text.
  """
  use Gettext, backend: FretmonkWeb.Gettext

  alias Fretmonk.Languages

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
  A price given in minor units (cents): the one formatter for prices (spec 070). The separators come
  from the catalog like `decimal/2`; whole amounts drop the fraction.

  `3900` USD is "US$39"; `1990` BRL is "R$ 19,90" in Portuguese and "R$ 19.90" in English.
  """
  @spec money(non_neg_integer(), :usd | :brl) :: String.t()
  def money(cents, currency) when is_integer(cents) and cents >= 0 and currency in [:usd, :brl] do
    whole = decimal(div(cents, 100), 0)

    amount =
      case rem(cents, 100) do
        0 -> whole
        fraction -> whole <> gettext("format.decimal.separator") <> pad(fraction)
      end

    currency_symbol(currency) <> amount
  end

  defp currency_symbol(:usd), do: "US$"
  defp currency_symbol(:brl), do: "R$ "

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

  @doc """
  A calendar day in the language `locale` (a language code such as `"en-US"`): the long month
  name from the catalog, e.g. `December 31, 2026` or `31 de dezembro de 2026`.
  """
  @spec day(Date.t() | DateTime.t(), String.t()) :: String.t()
  def day(%DateTime{} = datetime, locale), do: datetime |> DateTime.to_date() |> day(locale)

  def day(%Date{} = date, locale) do
    in_locale(locale, fn ->
      gettext("format.date.long",
        month: Gettext.gettext(FretmonkWeb.Gettext, "progress.month.long.#{date.month}"),
        day: date.day,
        year: date.year
      )
    end)
  end

  @doc """
  A moment in UTC, always ending with "UTC": `December 31, 2026, 04:20 UTC` in English and
  `31 de dezembro de 2026, 04:20 UTC` in Portuguese. `datetime` is read as UTC.
  """
  @spec utc_datetime(DateTime.t(), String.t()) :: String.t()
  def utc_datetime(%DateTime{} = datetime, locale) do
    utc = DateTime.shift_zone!(datetime, "Etc/UTC")

    in_locale(locale, fn ->
      gettext("format.datetime.utc",
        date: day(DateTime.to_date(utc), locale),
        time: "#{pad(utc.hour)}:#{pad(utc.minute)}"
      )
    end)
  end

  defp pad(number), do: number |> Integer.to_string() |> String.pad_leading(2, "0")

  defp in_locale(locale, fun),
    do: Gettext.with_locale(FretmonkWeb.Gettext, Languages.gettext_locale(locale), fun)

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
