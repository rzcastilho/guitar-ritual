defmodule GuitarRitual.Exercises.NameKeyTest do
  use ExUnit.Case, async: true

  alias GuitarRitual.Exercises.NameKey

  doctest NameKey

  test "trims and lower-cases" do
    assert NameKey.normalize("  Escalas Maiores") == "escalas maiores"
  end

  test "drops accents" do
    assert NameKey.normalize("ÉSCALA") == "escala"
    assert NameKey.normalize("Ação") == "acao"
  end

  test "treats precomposed and decomposed accents alike" do
    assert NameKey.normalize("é") == NameKey.normalize("é")
  end

  test "whitespace-only is empty" do
    assert NameKey.normalize("   \t") == ""
  end
end
