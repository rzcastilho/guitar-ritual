defmodule Fretmonk.Exercises.Exercise do
  @moduledoc """
  An exercise in a user's personal library (data-model.md § 1).

  `user_id`, `name_key` and `lock_version` are never cast: the owner comes from the
  `Scope`, the key is derived from the name and the version belongs to the update path.
  """
  use Ecto.Schema

  import Ecto.Changeset

  alias Fretmonk.Accounts.User
  alias Fretmonk.Entitlements

  alias Fretmonk.Exercises.{
    AudioItem,
    Category,
    ChordLabelMode,
    Chords,
    Fretboard,
    NameKey,
    ProMaterial,
    TabVariation,
    Tablature,
    VideoClip
  }

  alias Fretmonk.Templates.TemplateText

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @type t :: %__MODULE__{}

  schema "exercises" do
    belongs_to :user, User
    field :name, :string
    field :name_key, :string
    field :category, Ecto.Enum, values: Category.values()
    field :default_duration_minutes, :integer
    field :default_start_bpm, :integer
    field :default_target_bpm, :integer
    field :instructions, :string, default: ""
    field :lock_version, :integer, default: 1
    field :team_key, :string
    field :listed, :boolean, default: false
    field :source_key, :string
    field :source_title, :string
    field :source_author, :string
    field :clip_count, :integer, virtual: true
    field :audio_count, :integer, virtual: true
    field :tuning, Ecto.Enum, values: [:standard, :drop_d, :half_step_down], default: :standard
    field :has_tablature, :boolean, virtual: true
    field :fretboard, :map
    field :has_fretboard, :boolean, virtual: true
    field :chords, {:array, :map}, default: []
    field :chord_label_mode, ChordLabelMode, default: :notes
    field :chord_count, :integer, virtual: true
    # The team template an own exercise was copied from; never cast (set by the context).
    field :template_id, :binary_id
    # On a template row of the library: whether the user has an exercise copied from it.
    field :has_own_version, :boolean, virtual: true, default: false

    # Set by the screens from `Exercises.editable_exercise_ids/1`: an own exercise Free keeps read-only.
    field :read_only?, :boolean, virtual: true, default: false

    embeds_many :tablatures, TabVariation, on_replace: :delete

    has_many :clips, VideoClip, preload_order: [asc: :position], on_replace: :delete
    has_many :audio_items, AudioItem, preload_order: [asc: :position], on_replace: :delete
    has_many :texts, TemplateText

    timestamps(type: :utc_datetime_usec)
  end

  @doc """
  Validates user input; the stored `name` is trimmed and `instructions` kept as typed.

  `entitlements` is the account's `Fretmonk.Entitlements` entry: its clip, audio-link and
  tablature maxima bound the lists (`:unlimited` skips the check).

  `baseline` is what the Pro material of the new value is compared with (feature 069): the
  exercise itself by default (an edit), `nil` for a new exercise with nothing stored, or the team
  template a copy starts from. A capability the entitlements lack refuses any change of its
  material, never a removal (`ProMaterial.validate/3`).
  """
  def changeset(%__MODULE__{} = exercise, attrs, entitlements),
    do: changeset(exercise, attrs, entitlements, exercise)

  def changeset(%__MODULE__{} = exercise, attrs, entitlements, baseline) do
    exercise
    |> cast(attrs, [:instructions], empty_values: [nil])
    |> cast(attrs, [:name], empty_values: [nil])
    |> cast(attrs, [:category], message: fn _, _ -> "exercise.error.category_invalid" end)
    |> cast(attrs, [:default_duration_minutes],
      message: fn _, _ -> "exercise.error.duration_invalid" end
    )
    |> cast(attrs, [:default_start_bpm, :default_target_bpm],
      message: fn _, _ -> "exercise.error.tempo_whole_number" end
    )
    |> cast(attrs, [:tuning], message: fn _, _ -> "tablature.error.tuning_invalid" end)
    |> cast(attrs, [:chord_label_mode], message: fn _, _ -> "chords.error.label_mode" end)
    |> validate_required([:tuning], message: "tablature.error.tuning_invalid")
    |> update_change(:name, &String.trim/1)
    |> update_change(:instructions, &(&1 || ""))
    |> validate_required([:name], message: "exercise.error.name_required")
    |> validate_change(:name, fn
      :name, "" -> [name: "exercise.error.name_required"]
      :name, _ -> []
    end)
    |> validate_required([:category], message: "exercise.error.category_invalid")
    |> validate_required([:default_duration_minutes],
      message: "exercise.error.duration_invalid"
    )
    |> validate_required([:default_start_bpm, :default_target_bpm],
      message: "exercise.error.tempo_range"
    )
    |> validate_length(:name,
      max: 100,
      count: :codepoints,
      message: "exercise.error.name_too_long"
    )
    |> validate_length(:instructions,
      max: 10_000,
      count: :codepoints,
      message: "exercise.error.instructions_too_long"
    )
    |> validate_inclusion(:default_duration_minutes, Enum.to_list(5..120//5),
      message: "exercise.error.duration_invalid"
    )
    |> validate_number(:default_start_bpm,
      greater_than_or_equal_to: 40,
      less_than_or_equal_to: 240,
      message: "exercise.error.tempo_range"
    )
    |> validate_number(:default_target_bpm,
      greater_than_or_equal_to: 40,
      less_than_or_equal_to: 240,
      message: "exercise.error.tempo_range"
    )
    |> put_name_key()
    |> put_clips(attrs, Entitlements.limit(entitlements, :clips_per_exercise))
    |> put_audio_items(
      attrs,
      Entitlements.limit(entitlements, :audio_links_per_exercise),
      baseline
    )
    |> cast_tablatures(attrs, Entitlements.limit(entitlements, :tablatures_per_exercise))
    |> ensure_tablature()
    |> put_fretboard(attrs)
    |> put_chords(attrs)
    |> ProMaterial.validate(baseline, entitlements)
    |> check_constraint(:tablatures,
      name: :exercises_tablatures_shape,
      message: "tablature.error.limit"
    )
    |> check_constraint(:chords,
      name: :exercises_chords_valid,
      message: "chords.error.limit"
    )
    |> check_constraint(:chord_label_mode,
      name: :exercises_chord_label_mode_valid,
      message: "chords.error.label_mode"
    )
    |> check_constraint(:name,
      name: :exercises_name_length,
      message: "exercise.error.name_too_long"
    )
    |> check_constraint(:category,
      name: :exercises_category_valid,
      message: "exercise.error.category_invalid"
    )
    |> check_constraint(:default_duration_minutes,
      name: :exercises_duration_valid,
      message: "exercise.error.duration_invalid"
    )
    |> check_constraint(:default_start_bpm,
      name: :exercises_start_bpm_valid,
      message: "exercise.error.tempo_range"
    )
    |> check_constraint(:default_target_bpm,
      name: :exercises_target_bpm_valid,
      message: "exercise.error.tempo_range"
    )
    |> check_constraint(:instructions,
      name: :exercises_instructions_length,
      message: "exercise.error.instructions_too_long"
    )
    |> assoc_constraint(:user)
  end

  @doc """
  Whether the exercise is a team template or one of the user's own (derived from `team_key`).
  """
  @spec origin(t()) :: :template | :own
  def origin(%__MODULE__{team_key: nil}), do: :own
  def origin(%__MODULE__{}), do: :template

  @doc "Whether the exercise was copied from a ready-made plan by the team."
  @spec from_team?(t()) :: boolean()
  def from_team?(%__MODULE__{source_author: author}), do: author == "team"

  @doc """
  Whether the exercise was copied from a community plan: it records an author other than
  `"team"`. Rows from before the source was recorded (`source_author: nil`) are not community copies.
  """
  @spec from_community?(t()) :: boolean()
  def from_community?(%__MODULE__{source_author: author}),
    do: is_binary(author) and author != "team"

  @doc """
  Where an exercise comes from, one class for every surface that says so (library row, plan
  picker, editor): a team `:template`, a `:team_copy` of one (copied with a ready-made plan or
  customized in the editor), a `:community_copy`, or `:created` by the user.
  """
  @spec provenance(t()) :: :template | :team_copy | :community_copy | :created
  def provenance(%__MODULE__{} = exercise) do
    cond do
      origin(exercise) == :template -> :template
      customized?(exercise) -> :team_copy
      from_community?(exercise) -> :community_copy
      true -> :created
    end
  end

  @doc """
  Whether an own exercise was copied from a team template: customized in the editor or copied
  with a ready-made plan. Copies made before the source was recorded still count through
  `from_team?/1`.
  """
  @spec customized?(t()) :: boolean()
  def customized?(%__MODULE__{template_id: id} = exercise),
    do: not is_nil(id) or from_team?(exercise)

  @doc """
  Changeset used only by `Fretmonk.Templates`: `attrs` come from validated team input
  and hold the display copy, defaults, `team_key` and `listed`.
  """
  def template_changeset(%__MODULE__{} = exercise, attrs) do
    exercise
    |> cast(attrs, [
      :team_key,
      :listed,
      :name,
      :name_key,
      :instructions,
      :category,
      :default_duration_minutes,
      :default_start_bpm,
      :default_target_bpm,
      :tuning,
      :fretboard
    ])
    |> cast(attrs, [:chord_label_mode], message: fn _, _ -> "chords.error.label_mode" end)
    |> put_template_tablatures(attrs)
    |> put_chords(attrs)
    |> validate_required([
      :team_key,
      :name,
      :name_key,
      :category,
      :default_duration_minutes,
      :default_start_bpm,
      :default_target_bpm
    ])
    |> unique_constraint(:team_key, name: :exercises_team_key_index)
    |> check_constraint(:team_key, name: :exercises_team_key_format)
    |> check_constraint(:team_key, name: :exercises_owner_xor_team_key)
  end

  # Absent `tablatures` leaves the stored list untouched; present (already validated team input,
  # maps or `TabVariation` structs) replaces it whole.
  defp put_template_tablatures(changeset, attrs) do
    case Map.fetch(attrs, :tablatures) do
      {:ok, tablatures} when is_list(tablatures) ->
        put_embed(changeset, :tablatures, Enum.map(tablatures, &TabVariation.from_decoded/1))

      _ ->
        changeset
    end
  end

  # Absent `clips` leaves the stored list untouched; present replaces it (R-03).
  defp put_clips(changeset, attrs, max) do
    if Map.has_key?(attrs, "clips") or Map.has_key?(attrs, :clips) do
      changeset
      |> cast_assoc(:clips, with: &VideoClip.changeset/3, sort_param: nil)
      |> validate_growth(:clips, max, "clip.error.limit")
    else
      changeset
    end
  end

  # Absent `audio_items` leaves the stored list untouched; present replaces it.
  # What a copy of a team template starts with counts as stored (069, R-03), so a Free account can
  # customize a template that carries audio; it may keep or remove entries, never add.
  defp put_audio_items(changeset, attrs, max, baseline) do
    if Map.has_key?(attrs, "audio_items") or Map.has_key?(attrs, :audio_items) do
      changeset
      |> cast_assoc(:audio_items, with: &AudioItem.changeset/3, sort_param: nil)
      |> validate_growth(:audio_items, max, "audio.error.limit", baseline_count(baseline))
    else
      changeset
    end
  end

  # The growth-only rule (068, R-04): a saved list above the limit (a Pro list on Free) may keep
  # or shrink what it holds but never grow; a new exercise follows the plain limit.
  defp validate_growth(changeset, field, max, message, baseline_count \\ 0) do
    new_count = changeset |> get_field(field) |> length()
    stored = max(stored_count(changeset, field), baseline_count)

    if Entitlements.growth_allowed?(stored, new_count, max),
      do: changeset,
      else: add_error(changeset, field, message, count: max)
  end

  defp baseline_count(%{audio_items: items}) when is_list(items), do: length(items)
  defp baseline_count(_none), do: 0

  defp stored_count(%Ecto.Changeset{data: data}, field) do
    case Map.fetch!(data, field) do
      list when is_list(list) -> length(list)
      _not_loaded -> 0
    end
  end

  # Absent `tablatures` leaves the stored list untouched; present is validated whole (R-02, R-03):
  # one invalid tablature refuses the list and nothing is stored.
  defp cast_tablatures(changeset, attrs, max) do
    case Map.fetch(attrs, "tablatures") do
      {:ok, raw} ->
        put_tablatures(changeset, raw, max)

      :error ->
        case Map.fetch(attrs, :tablatures) do
          {:ok, raw} -> put_tablatures(changeset, raw, max)
          :error -> changeset
        end
    end
  end

  @doc """
  Decodes the list value `raw` (data-model.md § 3) with at most `max` variations and puts it as
  the exercise's `tablatures`, or adds the single error `{:tablatures, {key, bindings}}` naming the failing tablature and
  changes nothing.
  """
  @spec put_tablatures(Ecto.Changeset.t(), term(), pos_integer() | :unlimited) ::
          Ecto.Changeset.t()
  def put_tablatures(%Ecto.Changeset{} = changeset, raw, max) do
    # Decoded without the count cut-off: the count rule is the growth-only rule (068, R-04), so a
    # stored list above the limit can be saved again and only a growing one is refused.
    case Tablature.decode_list(raw, :unlimited) do
      {:ok, list} ->
        if Entitlements.growth_allowed?(stored_count(changeset, :tablatures), length(list), max),
          do: put_embed(changeset, :tablatures, Enum.map(list, &TabVariation.from_decoded/1)),
          else: add_error(changeset, :tablatures, "tablature.error.limit", count: max)

      {:error, {:limit, _}} ->
        add_error(changeset, :tablatures, "tablature.error.limit", count: max)

      {:error, {code, detail}} ->
        add_error(changeset, :tablatures, "tablature.error.#{code}", error_bindings(code, detail))
    end
  end

  # A new exercise written without a `tablatures` value starts with one blank tablature.
  defp ensure_tablature(changeset) do
    if get_field(changeset, :tablatures) == [],
      do: put_embed(changeset, :tablatures, [%TabVariation{}]),
      else: changeset
  end

  defp error_bindings(:invalid, _), do: []
  defp error_bindings(_code, name), do: [name: name]

  # Absent `fretboard` leaves the stored value untouched; present is validated whole (R-02).
  defp put_fretboard(changeset, attrs) do
    case Map.fetch(attrs, "fretboard") do
      {:ok, raw} ->
        Fretboard.put_change(changeset, raw)

      :error ->
        case Map.fetch(attrs, :fretboard) do
          {:ok, raw} -> Fretboard.put_change(changeset, raw)
          :error -> changeset
        end
    end
  end

  # Absent `chords` leaves the stored list untouched; present replaces it whole (data-model § 1.5).
  defp put_chords(changeset, attrs) do
    case Map.fetch(attrs, "chords") do
      {:ok, raw} ->
        Chords.put_change(changeset, raw)

      :error ->
        case Map.fetch(attrs, :chords) do
          {:ok, raw} -> Chords.put_change(changeset, raw)
          :error -> changeset
        end
    end
  end

  defp put_name_key(changeset) do
    case {fetch_change(changeset, :name), Keyword.has_key?(changeset.errors, :name)} do
      {{:ok, name}, false} -> put_change(changeset, :name_key, NameKey.normalize(name))
      _ -> changeset
    end
  end
end
