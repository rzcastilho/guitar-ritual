defmodule Fretmonk.Templates.Input do
  @moduledoc """
  Validation of the team's template input (data-model.md § 6).

  `validate_batch/1` checks the whole request and returns either the normalized items or
  *every* problem found, as `%{key, index, field, code, message}` maps. Messages are English,
  team-facing, and never echo the submitted name or instructions (research R-12).
  """
  use Ecto.Schema

  alias Fretmonk.Exercises.Category
  alias Fretmonk.Templates.MaterialInput

  @max_batch 200
  @key_format ~r/\A[a-z0-9][a-z0-9-]{0,63}\z/
  @languages ["pt", "en"]
  @durations Enum.to_list(5..120//5)
  @item_fields ~w(key category default_duration_minutes default_start_bpm default_target_bpm texts clips audio_items tablature tablatures fretboard chords chord_label_mode tuning)
  @categories Map.new(Category.values(), &{Atom.to_string(&1), &1})

  @primary_key false
  embedded_schema do
    field :key, :string
    field :category, Ecto.Enum, values: Category.values()
    field :default_duration_minutes, :integer
    field :default_start_bpm, :integer
    field :default_target_bpm, :integer
    field :texts, :map
    field :clips, {:array, :map}, default: []
    field :audio_items, {:array, :map}, default: []
    field :tablatures, {:array, :map}, default: []
    field :fretboard, :map
    field :chords, {:array, :map}, default: []
    field :chord_label_mode, :string, default: "notes"
    field :tuning, Ecto.Enum, values: [:standard, :drop_d, :half_step_down], default: :standard
  end

  @type error :: %{
          key: String.t() | nil,
          index: non_neg_integer(),
          field: String.t(),
          code: String.t(),
          message: String.t()
        }
  @type t :: %__MODULE__{}

  @doc "The languages a template text may be written in."
  def languages, do: @languages

  @doc """
  Validates a request body (`%{"templates" => [...]}`). On success every item has a trimmed
  name per language and `texts` shaped `%{"pt" => %{name: _, instructions: _}}`.
  """
  @spec validate_batch(term()) :: {:ok, [t()]} | {:error, [error()]}
  def validate_batch(params) do
    case fetch_templates(params) do
      {:error, error} ->
        {:error, [error]}

      {:ok, templates} ->
        results = templates |> Enum.with_index() |> Enum.map(&validate_item/1)
        errors = results |> Enum.flat_map(&elem(&1, 1)) |> Kernel.++(duplicate_errors(templates))

        case errors do
          [] -> {:ok, Enum.map(results, &elem(&1, 0))}
          _ -> {:error, errors}
        end
    end
  end

  defp fetch_templates(params) do
    case get(params, "templates") do
      [_ | _] = list when length(list) <= @max_batch ->
        {:ok, list}

      [_ | _] ->
        {:error,
         error(
           nil,
           0,
           "templates",
           "batch_too_large",
           "at most #{@max_batch} templates per request"
         )}

      _ ->
        {:error,
         error(nil, 0, "templates", "templates_required", "send a non-empty list of templates")}
    end
  end

  defp duplicate_errors(templates) do
    templates
    |> Enum.with_index()
    |> Enum.flat_map(fn {item, index} ->
      case get(item, "key") do
        key when is_binary(key) -> [{key, index}]
        _ -> []
      end
    end)
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
    |> Enum.flat_map(fn
      {key, [_first | repeats]} ->
        Enum.map(repeats, &error(key, &1, "key", "key_duplicate", "key appears more than once"))

      _ ->
        []
    end)
  end

  defp validate_item({item, index}) when is_map(item) do
    key = get(item, "key")
    label = if is_binary(key) and Regex.match?(@key_format, key), do: key
    errors = []

    errors =
      if label,
        do: errors,
        else: [
          error(
            nil,
            index,
            "key",
            "key_invalid",
            "must be 1–64 characters of a–z, 0–9 and -, starting with a letter or digit"
          )
          | errors
        ]

    errors = unknown_fields(item, label, index) ++ errors

    category = Map.get(@categories, get(item, "category"))

    errors =
      if category,
        do: errors,
        else: [
          error(label, index, "category", "category_invalid", "must be one of #{category_list()}")
          | errors
        ]

    duration = get(item, "default_duration_minutes")

    errors =
      if is_integer(duration) and duration in @durations,
        do: errors,
        else: [
          error(
            label,
            index,
            "default_duration_minutes",
            "duration_invalid",
            "must be one of 5, 10, …, 120"
          )
          | errors
        ]

    errors =
      Enum.reduce(["default_start_bpm", "default_target_bpm"], errors, fn field, acc ->
        value = get(item, field)

        if is_integer(value) and value in 40..240,
          do: acc,
          else: [
            error(label, index, field, "tempo_invalid", "must be a whole number 40–240") | acc
          ]
      end)

    {texts, text_errors} = validate_texts(get(item, "texts"), label, index)
    errors = text_errors ++ errors

    {material, material_problems} = MaterialInput.validate(item)

    errors =
      material_problems
      |> Enum.map(&error(label, index, &1.field, &1.code, &1.message))
      |> Enum.reverse()
      |> Kernel.++(errors)

    input = %__MODULE__{
      key: label,
      category: category,
      default_duration_minutes: duration,
      default_start_bpm: get(item, "default_start_bpm"),
      default_target_bpm: get(item, "default_target_bpm"),
      texts: texts,
      clips: material.clips,
      audio_items: material.audio_items,
      tablatures: material.tablatures,
      fretboard: material.fretboard,
      chords: material.chords,
      chord_label_mode: material.chord_label_mode,
      tuning: material.tuning
    }

    {input, Enum.reverse(errors)}
  end

  defp validate_item({_not_a_map, index}) do
    {nil, [error(nil, index, "key", "key_invalid", "each template must be an object with a key")]}
  end

  defp unknown_fields(item, label, index) do
    item
    |> Map.keys()
    |> Enum.map(&to_string/1)
    |> Enum.reject(&(&1 in @item_fields))
    |> Enum.sort()
    |> Enum.map(&error(label, index, &1, "field_unknown", "unknown field"))
  end

  defp validate_texts(texts, label, index) when is_map(texts) and map_size(texts) > 0 do
    texts = Map.new(texts, fn {lang, text} -> {to_string(lang), text} end)

    texts
    |> Enum.sort_by(&elem(&1, 0))
    |> Enum.reduce({%{}, []}, fn {lang, text}, {ok, errors} ->
      cond do
        lang not in @languages ->
          message = "language \"#{lang}\" is not supported; use pt or en"
          {ok, [error(label, index, "texts.#{lang}", "language_unsupported", message) | errors]}

        true ->
          case validate_text(text, label, index, lang) do
            {:ok, value} -> {Map.put(ok, lang, value), errors}
            {:error, text_errors} -> {ok, Enum.reverse(text_errors) ++ errors}
          end
      end
    end)
    |> then(fn {ok, errors} -> {ok, errors} end)
  end

  defp validate_texts(_, label, index) do
    {%{}, [error(label, index, "texts", "texts_required", "send at least one of pt or en")]}
  end

  defp validate_text(text, label, index, lang) when is_map(text) do
    name = get(text, "name")
    instructions = get(text, "instructions")
    trimmed = if is_binary(name), do: String.trim(name)
    path = "texts.#{lang}"

    name_errors =
      cond do
        trimmed in [nil, ""] ->
          [error(label, index, path <> ".name", "name_required", "name is required")]

        String.length(trimmed) > 100 ->
          [error(label, index, path <> ".name", "name_too_long", "name exceeds 100 characters")]

        true ->
          []
      end

    instruction_errors =
      cond do
        is_nil(instructions) ->
          []

        not is_binary(instructions) ->
          [error(label, index, path <> ".instructions", "instructions_invalid", "must be text")]

        String.length(instructions) > 10_000 ->
          [
            error(
              label,
              index,
              path <> ".instructions",
              "instructions_too_long",
              "instructions exceed 10,000 characters"
            )
          ]

        true ->
          []
      end

    case name_errors ++ instruction_errors do
      [] -> {:ok, %{name: trimmed, instructions: instructions || ""}}
      errors -> {:error, errors}
    end
  end

  defp validate_text(_, label, index, lang) do
    {:error, [error(label, index, "texts.#{lang}", "name_required", "each text needs a name")]}
  end

  defp category_list, do: Enum.map_join(Category.values(), ", ", &Atom.to_string/1)

  defp error(key, index, field, code, message),
    do: %{key: key, index: index, field: field, code: code, message: message}

  # Params arrive with string keys (JSON); atom keys are accepted for in-process callers.
  defp get(map, key) when is_map(map) do
    Enum.find_value(map, fn {k, value} -> if to_string(k) == key, do: {value} end)
    |> case do
      {value} -> value
      nil -> nil
    end
  end

  defp get(_, _), do: nil
end
