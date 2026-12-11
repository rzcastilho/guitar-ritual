defmodule FretmonkWeb.WeekLabelTest do
  use ExUnit.Case, async: false

  alias FretmonkWeb.WeekLabel

  @today ~D[2026-12-11]

  setup do
    on_exit(fn -> Gettext.put_locale(FretmonkWeb.Gettext, "pt_BR") end)
  end

  defp at(locale, fun) do
    Gettext.put_locale(FretmonkWeb.Gettext, locale)
    fun.()
  end

  test "same month in the current year" do
    monday = ~D[2026-11-23]
    assert at("en", fn -> WeekLabel.visible(monday, @today) end) == "Nov 23 – 29"
    assert at("pt_BR", fn -> WeekLabel.visible(monday, @today) end) == "23 – 29 de nov."

    assert at("en", fn -> WeekLabel.accessible(monday, @today) end) ==
             "Week of November 23 to 29"

    assert at("pt_BR", fn -> WeekLabel.accessible(monday, @today) end) ==
             "Semana de 23 a 29 de novembro"
  end

  test "crossing a month in the current year" do
    monday = ~D[2026-09-28]
    assert at("en", fn -> WeekLabel.visible(monday, @today) end) == "Sep 28 – Oct 4"
    assert at("pt_BR", fn -> WeekLabel.visible(monday, @today) end) == "28 de set. – 4 de out."

    assert at("en", fn -> WeekLabel.accessible(monday, @today) end) ==
             "Week of September 28 to October 4"

    assert at("pt_BR", fn -> WeekLabel.accessible(monday, @today) end) ==
             "Semana de 28 de setembro a 4 de outubro"
  end

  test "same month in another year shows the year" do
    monday = ~D[2025-11-24]
    assert at("en", fn -> WeekLabel.visible(monday, @today) end) == "Nov 24 – 30, 2025"
    assert at("pt_BR", fn -> WeekLabel.visible(monday, @today) end) == "24 – 30 de nov. de 2025"

    assert at("en", fn -> WeekLabel.accessible(monday, @today) end) ==
             "Week of November 24 to 30, 2025"

    assert at("pt_BR", fn -> WeekLabel.accessible(monday, @today) end) ==
             "Semana de 24 a 30 de novembro de 2025"
  end

  test "crossing a year shows both years" do
    monday = ~D[2025-12-29]

    assert at("en", fn -> WeekLabel.visible(monday, @today) end) ==
             "Dec 29, 2025 – Jan 4, 2026"

    assert at("pt_BR", fn -> WeekLabel.visible(monday, @today) end) ==
             "29 de dez. de 2025 – 4 de jan. de 2026"

    assert at("en", fn -> WeekLabel.accessible(monday, @today) end) ==
             "Week of December 29, 2025 to January 4, 2026"

    assert at("pt_BR", fn -> WeekLabel.accessible(monday, @today) end) ==
             "Semana de 29 de dezembro de 2025 a 4 de janeiro de 2026"
  end
end
