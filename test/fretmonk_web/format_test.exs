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
end
