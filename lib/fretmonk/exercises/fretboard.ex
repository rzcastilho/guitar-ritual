defmodule Fretmonk.Exercises.Fretboard do
  @moduledoc """
  Pure rules for an exercise's fretboard diagram (data-model.md § 2–3): the id catalogs read
  from the shared formula file, decoding and validating the stored configuration, normalizing
  extras and highlights against the base intervals, and building the client payload.

  Any invalid value refuses the whole diagram; nothing is partly accepted.
  """
  import Ecto.Changeset, only: [add_error: 3]

  @formulas_path Path.expand("../../../assets/js/music/formulas.json", __DIR__)
  @external_resource @formulas_path
  @formulas @formulas_path |> File.read!() |> Jason.decode!()

  @modes ["scale", "chord", "both", "manual"]
  @mark_types ["note", "root", "third", "fifth", "seventh", "highlight"]
  @mark_keys ~w(string fret type)
  @max_name 60
  @labels ["interval", "note"]
  @keys ~w(mode root scale chord chord_root extras highlights strings label mirrored region marks name)
  @region_keys ~w(kind from to shape position)
  @regions ["whole", "frets", "caged", "nps"]
  @shapes ["C", "A", "G", "E", "D"]
  @pentatonics ["minor_pentatonic", "major_pentatonic"]
  @default_region %{"kind" => "whole", "from" => 0, "to" => 17, "shape" => "E", "position" => 1}

  @scales @formulas
          |> Map.fetch!("scales")
          |> Map.new(fn {id, %{"intervals" => intervals}} -> {id, intervals} end)
  @chords @formulas
          |> Map.fetch!("chords")
          |> Map.new(fn {id, %{"intervals" => intervals}} -> {id, intervals} end)
  @scale_ids @formulas["scales"] |> Map.keys() |> Enum.sort()
  @chord_ids @formulas["chords"] |> Map.keys() |> Enum.sort()
  @interval_labels Map.fetch!(@formulas, "labels")

  @type t :: %{required(String.t()) => term()}

  @doc "The diagram modes (Blank is not stored)."
  @spec modes() :: [String.t()]
  def modes, do: @modes

  @doc "The mark types of a manual drawing, in button order."
  @spec mark_types() :: [String.t()]
  def mark_types, do: @mark_types

  @doc "Scale ids."
  @spec scales() :: [String.t()]
  def scales, do: @scale_ids

  @doc "Chord ids."
  @spec chords() :: [String.t()]
  def chords, do: @chord_ids

  @doc "The region kinds."
  @spec regions() :: [String.t()]
  def regions, do: @regions

  @doc "The CAGED shapes, in display order."
  @spec shapes() :: [String.t()]
  def shapes, do: @shapes

  @doc "The region of a new diagram: the whole neck."
  @spec default_region() :: map()
  def default_region, do: @default_region

  @doc "Default interval labels, indexed by semitone."
  @spec labels() :: [String.t()]
  def labels, do: @interval_labels

  @doc """
  The base intervals (semitones from the reference root) of a configuration: the scale in
  `"scale"`, the chord in `"chord"`, and the chord plus the scale shifted by
  `root - chord_root` in `"both"`.
  """
  @spec base(t()) :: MapSet.t(0..11)
  def base(%{"mode" => "scale", "scale" => scale}), do: MapSet.new(Map.fetch!(@scales, scale))
  def base(%{"mode" => "chord", "chord" => chord}), do: MapSet.new(Map.fetch!(@chords, chord))

  def base(%{"mode" => "both", "scale" => scale, "chord" => chord} = config) do
    shift = Integer.mod(config["root"] - config["chord_root"], 12)

    shifted = @scales |> Map.fetch!(scale) |> Enum.map(&rem(&1 + shift, 12))
    MapSet.union(MapSet.new(Map.fetch!(@chords, chord)), MapSet.new(shifted))
  end

  @doc """
  Decodes the form value (`"blank"`, a compact JSON string, or the equivalent map) and
  validates it. Returns `{:ok, nil}` for Blank.
  """
  @spec decode(String.t() | map() | term()) :: {:ok, t() | nil} | :error
  def decode("blank"), do: {:ok, nil}

  def decode(raw) when is_binary(raw) do
    case Jason.decode(raw) do
      {:ok, %{} = map} -> decode(map)
      _ -> :error
    end
  end

  def decode(%{} = map) do
    map =
      map
      |> Map.new(fn {key, value} -> {to_string(key), value} end)
      |> Map.put_new("region", @default_region)
      |> Map.put_new("marks", [])
      |> Map.put_new("name", "")

    if valid?(map), do: {:ok, map}, else: :error
  end

  def decode(_), do: :error

  @doc """
  Extras become the sorted unique extras minus the base; highlights become the sorted unique
  highlights within base ∪ extras, plus the root (0).
  """
  @spec normalize(t()) :: t()
  def normalize(%{"mode" => "manual"} = config), do: normalize_drawing(config)

  def normalize(config) do
    base = base(config)
    extras = config["extras"] |> Enum.uniq() |> Enum.reject(&MapSet.member?(base, &1))
    shown = MapSet.union(base, MapSet.new(extras))

    highlights =
      config["highlights"]
      |> Enum.filter(&MapSet.member?(shown, &1))
      |> Kernel.++([0])
      |> Enum.uniq()
      |> Enum.sort()

    normalize_drawing(%{config | "extras" => Enum.sort(extras), "highlights" => highlights})
  end

  # Marks sorted by string then fret, name trimmed; kept as given in every mode.
  defp normalize_drawing(config) do
    %{
      config
      | "marks" => Enum.sort_by(config["marks"], &{&1["string"], &1["fret"]}),
        "name" => String.trim(config["name"])
    }
  end

  @doc """
  Decodes `raw` and puts the normalized `fretboard` (or `nil` for Blank) on the changeset, or
  adds the single error `{:fretboard, "fretboard.error.invalid"}`.
  """
  @spec put_change(Ecto.Changeset.t(), term()) :: Ecto.Changeset.t()
  def put_change(%Ecto.Changeset{} = changeset, raw) do
    case decode(raw) do
      {:ok, nil} -> Ecto.Changeset.put_change(changeset, :fretboard, nil)
      {:ok, config} -> Ecto.Changeset.put_change(changeset, :fretboard, normalize(config))
      :error -> add_error(changeset, :fretboard, "fretboard.error.invalid")
    end
  end

  @doc "Whether the exercise has a diagram."
  @spec has_diagram?(%{fretboard: map() | nil}) :: boolean()
  def has_diagram?(%{fretboard: fretboard}), do: fretboard != nil

  @doc "The map sent to the client: the configuration plus the tuning, or `nil` for Blank."
  @spec to_payload(map() | nil, atom() | String.t()) :: map() | nil
  def to_payload(nil, _tuning), do: nil
  def to_payload(fretboard, tuning), do: Map.put(fretboard, "tuning", to_string(tuning))

  defp valid?(map) do
    Enum.sort(Map.keys(map)) == Enum.sort(@keys) and
      map["mode"] in @modes and map["scale"] in @scale_ids and map["chord"] in @chord_ids and
      map["label"] in @labels and pitch_class?(map["root"]) and pitch_class?(map["chord_root"]) and
      intervals?(map["extras"]) and intervals?(map["highlights"]) and
      strings?(map["strings"]) and is_boolean(map["mirrored"]) and region?(map["region"], map) and
      marks?(map["marks"]) and name?(map["name"])
  end

  defp region?(%{} = region, map) do
    Enum.sort(Map.keys(region)) == Enum.sort(@region_keys) and
      region["kind"] in @regions and fret?(region["from"]) and fret?(region["to"]) and
      region["from"] <= region["to"] and region["shape"] in @shapes and
      is_integer(region["position"]) and region["position"] in 1..7//1 and
      nps_applicable?(region, map)
  end

  defp region?(_, _), do: false

  defp nps_applicable?(%{"kind" => "nps"} = region, map) do
    max = if map["scale"] in @pentatonics, do: 5, else: 7
    map["mode"] in ["scale", "manual"] and map["scale"] != "blues" and region["position"] <= max
  end

  defp nps_applicable?(_, _), do: true

  defp marks?(marks) when is_list(marks) do
    Enum.all?(marks, &mark?/1) and
      marks |> Enum.map(&{&1["string"], &1["fret"]}) |> then(&(&1 == Enum.uniq(&1)))
  end

  defp marks?(_), do: false

  defp mark?(%{} = mark) do
    Enum.sort(Map.keys(mark)) == Enum.sort(@mark_keys) and
      is_integer(mark["string"]) and mark["string"] in 1..6//1 and fret?(mark["fret"]) and
      mark["type"] in @mark_types
  end

  defp mark?(_), do: false

  defp name?(name) when is_binary(name) do
    String.valid?(name) and name |> String.trim() |> String.graphemes() |> length() <= @max_name
  end

  defp name?(_), do: false

  defp fret?(value), do: is_integer(value) and value in 0..17

  defp pitch_class?(value), do: is_integer(value) and value in 0..11

  defp intervals?(list),
    do: is_list(list) and length(list) <= 12 and Enum.all?(list, &pitch_class?/1)

  defp strings?(list), do: is_list(list) and length(list) == 6 and Enum.all?(list, &is_boolean/1)
end
