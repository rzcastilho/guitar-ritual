defmodule FretmonkWeb.FormatTest do
  use ExUnit.Case, async: true

  alias FretmonkWeb.Format

  defp in_locale(locale, fun) do
    previous = Gettext.get_locale(FretmonkWeb.Gettext)
    Gettext.put_locale(FretmonkWeb.Gettext, locale)

    try do
      fun.()
    after
      Gettext.put_locale(FretmonkWeb.Gettext, previous)
    end
  end

  describe "decimal/2" do
    test "uses the point in English and the comma in Portuguese" do
      assert in_locale("en", fn -> Format.decimal(81.5, 1) end) == "81.5"
      assert in_locale("pt_BR", fn -> Format.decimal(81.5, 1) end) == "81,5"
    end

    test "pads to the requested digits and accepts integers" do
      assert in_locale("en", fn -> Format.decimal(3, 2) end) == "3.00"
      assert in_locale("pt_BR", fn -> Format.decimal(0.75, 2) end) == "0,75"
      assert in_locale("en", fn -> Format.decimal(12, 0) end) == "12"
    end

    test "groups thousands and keeps the sign" do
      assert in_locale("en", fn -> Format.decimal(1_234_567.891, 1) end) == "1,234,567.9"
      assert in_locale("pt_BR", fn -> Format.decimal(-1234.5, 1) end) == "-1.234,5"
    end
  end

  describe "ordinal/1" do
    test "English suffixes, including the teens" do
      ordinals =
        in_locale("en", fn ->
          Enum.map([1, 2, 3, 4, 11, 12, 13, 21, 22, 23, 101, 111], &Format.ordinal/1)
        end)

      assert ordinals ==
               ~w(1st 2nd 3rd 4th 11th 12th 13th 21st 22nd 23rd 101st 111th)
    end

    test "Portuguese uses one form" do
      assert in_locale("pt_BR", fn -> Enum.map([1, 2, 3, 11], &Format.ordinal/1) end) ==
               ["1ª", "2ª", "3ª", "11ª"]
    end
  end

  describe "day/2 and utc_datetime/2" do
    test "write the long date in each language" do
      date = ~D[2026-12-31]
      assert Format.day(date, "en-US") == "December 31, 2026"
      assert Format.day(date, "pt-BR") == "31 de dezembro de 2026"
    end

    test "day/2 accepts a DateTime" do
      assert Format.day(~U[2026-03-05 23:59:59Z], "en-US") == "March 5, 2026"
    end

    test "utc_datetime/2 always ends with UTC" do
      moment = ~U[2026-12-31 04:20:33Z]
      assert Format.utc_datetime(moment, "en-US") == "December 31, 2026, 04:20 UTC"
      assert Format.utc_datetime(moment, "pt-BR") == "31 de dezembro de 2026, 04:20 UTC"
    end

    test "utc_datetime/2 pads hours and minutes" do
      assert Format.utc_datetime(~U[2026-01-02 03:04:00Z], "en-US") ==
               "January 2, 2026, 03:04 UTC"
    end

    test "leave the process locale as it was" do
      Gettext.put_locale(FretmonkWeb.Gettext, "en")
      Format.day(~D[2026-12-31], "pt-BR")
      assert Gettext.get_locale(FretmonkWeb.Gettext) == "en"
    end
  end

  describe "money/2" do
    test "whole amounts drop the fraction" do
      assert in_locale("en", fn -> Format.money(3900, :usd) end) == "US$39"
      assert in_locale("pt_BR", fn -> Format.money(3900, :usd) end) == "US$39"
      assert in_locale("pt_BR", fn -> Format.money(14_900, :brl) end) == "R$ 149"
    end

    test "cents use the language's separator" do
      assert in_locale("pt_BR", fn -> Format.money(1990, :brl) end) == "R$ 19,90"
      assert in_locale("en", fn -> Format.money(1990, :brl) end) == "R$ 19.90"
      assert in_locale("en", fn -> Format.money(550, :usd) end) == "US$5.50"
    end

    test "pads single-digit cents and groups thousands" do
      assert in_locale("en", fn -> Format.money(1_234_505, :usd) end) == "US$12,345.05"
      assert in_locale("pt_BR", fn -> Format.money(1_234_505, :brl) end) == "R$ 12.345,05"
    end

    test "zero" do
      assert in_locale("en", fn -> Format.money(0, :usd) end) == "US$0"
    end
  end
end
