defmodule Fretmonk.Gallery.PlanInput do
  @moduledoc """
  Validation of the team's ready-made plan input (data-model.md § 6).

  `validate_batch/2` checks the whole request and returns either the normalized items or
  *every* problem found, as `%{key, index, field, code, message}` maps (the shape of
  `Fretmonk.Templates.Input`). Messages are English, team-facing, and never echo the
  submitted titles or descriptions.
  """
  use Ecto.Schema

  alias Fretmonk.Entitlements
  alias Fretmonk.Gallery.{Level, Topic}

  @max_batch 100
  @key_format ~r/\A[a-z0-9][a-z0-9-]{0,63}\z/
  @languages ["pt", "en"]
  @tools ["metronome"]
  @durations Enum.to_list(5..120//5)
  @item_fields ~w(key level topics texts blocks)
  @block_fields ~w(template day position duration_minutes start_bpm target_bpm tools)

  @primary_key false
  embedded_schema do
    field :key, :string
    field :level, :string
    field :topics, {:array, :string}
    field :texts, :map
    field :blocks, {:array, :map}
  end

  @type error :: %{
          key: String.t() | nil,
          index: non_neg_integer(),
          field: String.t(),
          code: String.t(),
          message: String.t()
        }
  @type t :: %__MODULE__{}

  @doc """
  Validates a request body (`%{"plans" => [...]}`). `visible_template_keys` are the keys of the
  templates a block may reference (after the request's own templates are applied).

  On success every item has trimmed titles, `topics` distinct in fixed-list order, `texts`
  shaped `%{"pt" => %{title: _, description: _}}` and `blocks` ordered by `(day, position)`,
  each with `tools` defaulting to `[]`.
  """
  @spec validate_batch(term(), MapSet.t(String.t())) :: {:ok, [t()]} | {:error, [error()]}
  def validate_batch(params, %MapSet{} = visible_template_keys) do
    case fetch_plans(params) do
      {:error, error} ->
        {:error, [error]}

      {:ok, plans} ->
        results =
          plans
          |> Enum.with_index()
          |> Enum.map(&validate_item(&1, visible_template_keys))

        errors = Enum.flat_map(results, &elem(&1, 1)) ++ duplicate_errors(plans)

        case errors do
          [] -> {:ok, Enum.map(results, &elem(&1, 0))}
          _ -> {:error, errors}
        end
    end
  end

  defp fetch_plans(params) do
    case get(params, "plans") do
      [_ | _] = list when length(list) <= @max_batch ->
        {:ok, list}

      [_ | _] ->
        {:error,
         error(nil, 0, "plans", "batch_too_large", "at most #{@max_batch} plans per request")}

      _ ->
        {:error, error(nil, 0, "plans", "plans_required", "send a non-empty list of plans")}
    end
  end

  defp duplicate_errors(plans) do
    plans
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

  defp validate_item({item, index}, visible) when is_map(item) do
    key = get(item, "key")
    label = if is_binary(key) and Regex.match?(@key_format, key), do: key

    key_errors =
      if label,
        do: [],
        else: [
          error(
            nil,
            index,
            "key",
            "key_invalid",
            "must be 1–64 characters of a–z, 0–9 and -, starting with a letter or digit"
          )
        ]

    unknown = unknown_fields(item, @item_fields, label, index, "")
    {level, level_errors} = validate_level(get(item, "level"), label, index)
    {topics, topic_errors} = validate_topics(get(item, "topics"), label, index)
    {texts, text_errors} = validate_texts(get(item, "texts"), label, index)
    {blocks, block_errors} = validate_blocks(get(item, "blocks"), label, index, visible)

    input = %__MODULE__{key: label, level: level, topics: topics, texts: texts, blocks: blocks}
    {input, key_errors ++ unknown ++ level_errors ++ topic_errors ++ text_errors ++ block_errors}
  end

  defp validate_item({_not_a_map, index}, _visible) do
    {nil, [error(nil, index, "key", "key_invalid", "each plan must be an object with a key")]}
  end

  defp unknown_fields(map, allowed, label, index, prefix) do
    map
    |> Map.keys()
    |> Enum.map(&to_string/1)
    |> Enum.reject(&(&1 in allowed))
    |> Enum.sort()
    |> Enum.map(&error(label, index, prefix <> &1, "field_unknown", "unknown field"))
  end

  defp validate_level(value, label, index) do
    case Level.cast(value) do
      {:ok, level} ->
        {level, []}

      :error ->
        message = "must be one of #{Enum.join(Level.values(), ", ")}"
        {nil, [error(label, index, "level", "level_invalid", message)]}
    end
  end

  defp validate_topics([_ | _] = topics, label, index) do
    {valid, errors} =
      topics
      |> Enum.with_index()
      |> Enum.reduce({[], []}, fn {topic, i}, {valid, errors} ->
        cond do
          Topic.cast(topic) == :error ->
            message = "must be one of #{Enum.join(Topic.values(), ", ")}"
            {valid, [error(label, index, "topics[#{i}]", "topic_invalid", message) | errors]}

          topic in valid ->
            message = "topic appears more than once"
            {valid, [error(label, index, "topics[#{i}]", "topic_duplicate", message) | errors]}

          true ->
            {[topic | valid], errors}
        end
      end)

    {Enum.filter(Topic.values(), &(&1 in valid)), Enum.reverse(errors)}
  end

  defp validate_topics(_, label, index) do
    {[], [error(label, index, "topics", "topics_required", "send at least one topic")]}
  end

  defp validate_texts(texts, label, index) when is_map(texts) and map_size(texts) > 0 do
    texts
    |> Map.new(fn {lang, text} -> {to_string(lang), text} end)
    |> Enum.sort_by(&elem(&1, 0))
    |> Enum.reduce({%{}, []}, fn {lang, text}, {ok, errors} ->
      if lang in @languages do
        case validate_text(text, label, index, lang) do
          {:ok, value} -> {Map.put(ok, lang, value), errors}
          {:error, text_errors} -> {ok, errors ++ text_errors}
        end
      else
        message = "language \"#{lang}\" is not supported; use pt or en"
        {ok, errors ++ [error(label, index, "texts.#{lang}", "language_unsupported", message)]}
      end
    end)
  end

  defp validate_texts(_, label, index) do
    {%{}, [error(label, index, "texts", "texts_required", "send at least one of pt or en")]}
  end

  defp validate_text(text, label, index, lang) when is_map(text) do
    title = get(text, "title")
    description = get(text, "description")
    trimmed = if is_binary(title), do: String.trim(title)
    path = "texts.#{lang}"

    title_errors =
      cond do
        trimmed in [nil, ""] ->
          [error(label, index, path <> ".title", "title_required", "title is required")]

        String.length(trimmed) > 100 ->
          [
            error(
              label,
              index,
              path <> ".title",
              "title_too_long",
              "title exceeds 100 characters"
            )
          ]

        true ->
          []
      end

    description_errors =
      cond do
        is_nil(description) ->
          []

        not is_binary(description) ->
          [error(label, index, path <> ".description", "description_invalid", "must be text")]

        String.length(description) > 10_000 ->
          message = "description exceeds 10,000 characters"
          [error(label, index, path <> ".description", "description_too_long", message)]

        true ->
          []
      end

    case title_errors ++ description_errors do
      [] -> {:ok, %{title: trimmed, description: description || ""}}
      errors -> {:error, errors}
    end
  end

  defp validate_text(_, label, index, lang) do
    {:error, [error(label, index, "texts.#{lang}.title", "title_required", "title is required")]}
  end

  defp validate_blocks([_ | _] = blocks, label, index, visible) do
    results =
      blocks
      |> Enum.with_index()
      |> Enum.map(fn {block, i} -> validate_block(block, i, label, index, visible) end)

    errors = Enum.flat_map(results, &elem(&1, 1))
    valid = results |> Enum.map(&elem(&1, 0)) |> Enum.reject(&is_nil/1)

    {position_errors, valid} = check_positions(valid, results, label, index)
    day_errors = day_full_errors(blocks, label, index)

    sorted = Enum.sort_by(valid, &{&1.day, &1.position})
    {sorted, errors ++ position_errors ++ day_errors}
  end

  defp validate_blocks(_, label, index, _visible) do
    {[], [error(label, index, "blocks", "blocks_required", "send at least one block")]}
  end

  defp validate_block(block, i, label, index, visible) when is_map(block) do
    path = "blocks[#{i}]"
    template = get(block, "template")
    day = get(block, "day")
    position = get(block, "position")
    duration = get(block, "duration_minutes")
    tools = get(block, "tools")

    errors =
      unknown_fields(block, @block_fields, label, index, path <> ".") ++
        template_errors(template, path, label, index, visible) ++
        integer_error(
          day,
          1..7,
          path <> ".day",
          "day_invalid",
          "must be a whole number 1–7",
          label,
          index
        ) ++
        integer_error(
          position,
          1..Entitlements.safety(:blocks_per_day),
          path <> ".position",
          "position_invalid",
          "must be a whole number 1–#{Entitlements.safety(:blocks_per_day)}",
          label,
          index
        ) ++
        duration_errors(duration, path, label, index) ++
        Enum.flat_map(["start_bpm", "target_bpm"], fn field ->
          integer_error(
            get(block, field),
            40..240,
            "#{path}.#{field}",
            "tempo_invalid",
            "must be a whole number 40–240",
            label,
            index
          )
        end) ++
        tools_errors(tools, path, label, index)

    entry = %{
      template: template,
      day: day,
      position: position,
      duration_minutes: duration,
      start_bpm: get(block, "start_bpm"),
      target_bpm: get(block, "target_bpm"),
      tools: if(is_list(tools), do: tools, else: []),
      index: i
    }

    {if(errors == [], do: entry), errors}
  end

  defp validate_block(_, i, label, index, _visible) do
    {nil, [error(label, index, "blocks[#{i}]", "block_invalid", "each block must be an object")]}
  end

  defp template_errors(template, path, label, index, visible) do
    if is_binary(template) and MapSet.member?(visible, template) do
      []
    else
      shown = if is_binary(template) and String.length(template) <= 64, do: template, else: "?"
      message = "template \"#{shown}\" does not exist or has no pt name"
      [error(label, index, path <> ".template", "template_unknown", message)]
    end
  end

  defp integer_error(value, range, field, code, message, label, index) do
    if is_integer(value) and value in range,
      do: [],
      else: [error(label, index, field, code, message)]
  end

  defp duration_errors(duration, path, label, index) do
    if is_integer(duration) and duration in @durations,
      do: [],
      else: [
        error(
          label,
          index,
          path <> ".duration_minutes",
          "duration_invalid",
          "must be one of 5, 10, …, 120"
        )
      ]
  end

  defp tools_errors(nil, _path, _label, _index), do: []

  defp tools_errors(tools, path, label, index) do
    if is_list(tools) and Enum.all?(tools, &(&1 in @tools)) and tools == Enum.uniq(tools),
      do: [],
      else: [
        error(
          label,
          index,
          path <> ".tools",
          "tool_invalid",
          "must be a list without repeats of: #{Enum.join(@tools, ", ")}"
        )
      ]
  end

  # A repeated (day, position) is reported on every block after the first. Blocks with an
  # invalid day or position were already reported and are not checked again.
  defp check_positions(valid, _results, label, index) do
    {kept, errors, _seen} =
      valid
      |> Enum.sort_by(& &1.index)
      |> Enum.reduce({[], [], MapSet.new()}, fn block, {kept, errors, seen} ->
        slot = {block.day, block.position}

        if MapSet.member?(seen, slot) do
          message = "position #{block.position} is already used on day #{block.day}"

          error =
            error(label, index, "blocks[#{block.index}].position", "position_duplicate", message)

          {kept, [error | errors], seen}
        else
          {[block | kept], errors, MapSet.put(seen, slot)}
        end
      end)

    {Enum.reverse(errors), Enum.reverse(kept)}
  end

  defp day_full_errors(blocks, label, index) do
    blocks
    |> Enum.flat_map(fn block ->
      case get(block, "day") do
        day when is_integer(day) and day in 1..7 -> [day]
        _ -> []
      end
    end)
    |> Enum.frequencies()
    |> Enum.filter(fn {_day, count} -> count > Entitlements.safety(:blocks_per_day) end)
    |> Enum.sort()
    |> Enum.map(fn {day, _count} ->
      error(
        label,
        index,
        "blocks",
        "day_full",
        "day #{day} has more than #{Entitlements.safety(:blocks_per_day)} blocks"
      )
    end)
  end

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
