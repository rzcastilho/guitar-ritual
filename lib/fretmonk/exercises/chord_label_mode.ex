defmodule Fretmonk.Exercises.ChordLabelMode do
  @moduledoc """
  How an exercise's chord boxes label their circles: `:notes` or `:intervals`
  (data-model.md § 1.2).

  Casting is strict; loading is lenient so a raw unknown stored value reads as `:notes`.
  """
  use Ecto.Type

  @type t :: :notes | :intervals

  @impl true
  def type, do: :string

  @impl true
  def cast(value) when value in [:notes, :intervals], do: {:ok, value}
  def cast("notes"), do: {:ok, :notes}
  def cast("intervals"), do: {:ok, :intervals}
  def cast(_), do: :error

  @impl true
  def load("intervals"), do: {:ok, :intervals}
  def load(_), do: {:ok, :notes}

  @impl true
  def dump(value) when value in [:notes, :intervals], do: {:ok, Atom.to_string(value)}
  def dump(_), do: :error

  @doc "Reads a jsonb/document value: `\"intervals\"` when it is `\"intervals\"`, else `\"notes\"`."
  @spec read(term()) :: String.t()
  def read(value) when value in ["intervals", :intervals], do: "intervals"
  def read(_), do: "notes"
end
