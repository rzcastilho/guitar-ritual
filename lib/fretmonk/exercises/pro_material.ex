defmodule Fretmonk.Exercises.ProMaterial do
  @moduledoc """
  The write rule of Pro material on an exercise (feature 069, contracts/server-write-rules.md).

  An account whose entitlements lack a Pro capability may keep, or remove, what is stored for
  that capability, but never add, change or reorder it. The rule compares the projection of the
  new value with the projection of a baseline (the stored exercise, an empty one, or the team
  template a copy starts from). Every check is a no-op for a capability the entitlements hold, and
  none reads the tier by name: only `Fretmonk.Entitlements.capability?/2`.

  A refused part adds one error to the changeset, so the save is refused as a whole.
  """
  import Ecto.Changeset, only: [add_error: 3, get_field: 2]

  alias Ecto.Changeset
  alias Fretmonk.Entitlements
  alias Fretmonk.Exercises.Exercise

  @type region ::
          :whole
          | {:frets, integer(), integer()}
          | {:caged, String.t(), integer()}
          | {:nps, integer()}

  @type projection :: %{audio: [tuple()], region: region(), marks: MapSet.t()}

  @doc """
  What the rule compares: the audio entries in position order, the region of the diagram and the
  set of marks. `nil` (no exercise) and a Blank diagram give the empty projection.
  """
  @spec project(Exercise.t() | nil) :: projection()
  def project(nil), do: %{audio: [], region: :whole, marks: MapSet.new()}

  def project(%{} = exercise) do
    %{
      audio: project_audio(Map.get(exercise, :audio_items)),
      region: project_region(Map.get(exercise, :fretboard)),
      marks: project_marks(Map.get(exercise, :fretboard))
    }
  end

  @doc """
  Adds the Pro errors of `changeset` against `baseline` for every capability `entitlements`
  lack: `audio_items` with `pro.error.audio_changed`, `fretboard` with `pro.error.region_changed`,
  `pro.error.caged_changed` or `pro.error.drawing_changed`.
  """
  @spec validate(Changeset.t(), Exercise.t() | nil, Entitlements.t()) :: Changeset.t()
  def validate(%Changeset{} = changeset, baseline, entitlements) do
    stored = project(baseline)

    new = %{
      audio: project_audio(get_field(changeset, :audio_items)),
      region: project_region(get_field(changeset, :fretboard)),
      marks: project_marks(get_field(changeset, :fretboard))
    }

    changeset
    |> check(entitlements, :add_backing_audio, fn ->
      subsequence?(new.audio, stored.audio) or {:audio_items, "pro.error.audio_changed"}
    end)
    |> check(entitlements, :edit_fretboard_regions, fn ->
      region_ok?(new.region, stored.region, [:frets, :nps]) or
        {:fretboard, "pro.error.region_changed"}
    end)
    |> check(entitlements, :edit_caged, fn ->
      region_ok?(new.region, stored.region, [:caged]) or
        {:fretboard, "pro.error.caged_changed"}
    end)
    |> check(entitlements, :edit_drawings, fn ->
      MapSet.subset?(new.marks, stored.marks) or {:fretboard, "pro.error.drawing_changed"}
    end)
  end

  defp check(changeset, entitlements, capability, run) do
    if Entitlements.capability?(entitlements, capability) do
      changeset
    else
      case run.() do
        true -> changeset
        {field, message} -> add_error(changeset, field, message)
      end
    end
  end

  # The whole neck holds no setting, so it always passes. A region of the kinds this check owns
  # passes only when it is the stored one; the other kinds belong to another capability.
  defp region_ok?(:whole, _stored, _kinds), do: true

  defp region_ok?(new, stored, kinds) do
    kind(new) not in kinds or new == stored
  end

  defp kind(region) when is_tuple(region), do: elem(region, 0)

  # `new` must be `baseline` with entries removed: the entries keep their order, renumbering
  # (the position itself is not part of the projection) is ignored.
  defp subsequence?([], _baseline), do: true
  defp subsequence?(_new, []), do: false
  defp subsequence?([entry | rest], [entry | baseline]), do: subsequence?(rest, baseline)
  defp subsequence?(new, [_skipped | baseline]), do: subsequence?(new, baseline)

  defp project_audio(items) when is_list(items) do
    items
    |> Enum.sort_by(&(&1.position || 0))
    |> Enum.map(&{&1.url, &1.start_seconds, &1.end_seconds, &1.name, &1.kind, &1.loop})
  end

  defp project_audio(_not_loaded_or_nil), do: []

  defp project_region(%{"region" => %{"kind" => "frets"} = region}),
    do: {:frets, region["from"], region["to"]}

  defp project_region(%{"region" => %{"kind" => "caged"} = region}),
    do: {:caged, region["shape"], region["position"]}

  defp project_region(%{"region" => %{"kind" => "nps"} = region}), do: {:nps, region["position"]}
  defp project_region(_whole_or_blank), do: :whole

  defp project_marks(%{"marks" => marks}) when is_list(marks),
    do: MapSet.new(marks, &{&1["string"], &1["fret"], &1["type"]})

  defp project_marks(_blank), do: MapSet.new()
end
