defmodule GuitarRitual.Exercises.NameKey do
  @moduledoc """
  The comparison key of an exercise name (data-model.md § 3): trimmed, accent-free
  and lower-case. Used for the stored `name_key`, search terms and duplicate checks.
  """

  @doc """
      iex> GuitarRitual.Exercises.NameKey.normalize("  Ação")
      "acao"
  """
  @spec normalize(String.t()) :: String.t()
  def normalize(string) when is_binary(string) do
    string
    |> String.trim()
    |> String.normalize(:nfd)
    |> String.replace(~r/\p{Mn}/u, "")
    |> String.downcase()
  end
end
