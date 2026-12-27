defmodule Fretmonk.Templates.MaterialInput do
  @moduledoc """
  Validation of the material of one template item (data-model.md § 8): `clips`, `audio_items`,
  `tablature` or `tablatures`, `fretboard` and `tuning`.

  The JSON shape is checked here (so `"90"` is not silently cast to a number); the value rules
  are those of an own exercise, reused from `VideoClip.changeset/3`, `AudioItem.changeset/3`,
  `YouTubeLink`, `Tablature.decode_list_at/2` and `Fretboard.decode/1`. Messages are fixed texts and
  never echo the submitted values.
  """
  alias Fretmonk.Entitlements
  alias Fretmonk.Exercises.{AudioItem, Chords, Fretboard, Tablature, VideoClip, YouTubeLink}

  @tunings %{"standard" => :standard, "drop_d" => :drop_d, "half_step_down" => :half_step_down}
  @kinds %{"backing" => :backing, "reference" => :reference}
  @clip_keys ~w(url start_seconds end_seconds name loop)
  @audio_keys ~w(url start_seconds end_seconds name kind loop)

  @type problem :: %{field: String.t(), code: String.t(), message: String.t()}
  @type material :: %{
          clips: [map()],
          audio_items: [map()],
          tablatures: [Tablature.variation()],
          fretboard: map() | nil,
          chords: [map()],
          chord_label_mode: String.t(),
          tuning: :standard | :drop_d | :half_step_down
        }

  @doc """
  Validates the material fields of a template item (a map with string keys). Returns the
  normalized material and every problem found, in field order.
  """
  @spec validate(map()) :: {material(), [problem()]}
  def validate(item) when is_map(item) do
    {clips, clip_problems} = entries(get(item, "clips"), "clips", &clip/2)
    {audio, audio_problems} = entries(get(item, "audio_items"), "audio_items", &audio/2)

    {tablatures, tablature_problems} =
      tablatures(get(item, "tablature"), get(item, "tablatures"))

    {fretboard, fretboard_problems} = fretboard(get(item, "fretboard"))
    {chords, chords_problems} = chords(get(item, "chords"))
    {label_mode, label_mode_problems} = label_mode(get(item, "chord_label_mode"))
    {tuning, tuning_problems} = tuning(get(item, "tuning"))

    material = %{
      clips: clips,
      audio_items: audio,
      tablatures: tablatures,
      fretboard: fretboard,
      chords: chords,
      chord_label_mode: label_mode,
      tuning: tuning
    }

    problems =
      tuning_problems ++
        clip_problems ++
        audio_problems ++
        tablature_problems ++ fretboard_problems ++ chords_problems ++ label_mode_problems

    {material, problems}
  end

  # --- tuning, tablature, fretboard -----------------------------------------------------

  defp tuning(nil), do: {:standard, []}

  defp tuning(value) when is_binary(value) do
    case Map.fetch(@tunings, value) do
      {:ok, tuning} -> {tuning, []}
      :error -> {:standard, [tuning_problem()]}
    end
  end

  defp tuning(_), do: {:standard, [tuning_problem()]}

  defp tuning_problem,
    do: problem("tuning", "tuning_invalid", "must be one of standard, drop_d, half_step_down")

  # The legacy `tablature` map is read as one unlabeled tablature with no tempo hint; `tablatures`
  # is the ordered list. Both together are refused (contracts/sharing-formats.md § 2).
  defp tablatures(nil, nil), do: {blank_tablatures(), []}

  defp tablatures(legacy, list) when not is_nil(legacy) and not is_nil(list) do
    {blank_tablatures(),
     [problem("tablature", "tablature_conflict", "send tablature or tablatures, not both")]}
  end

  defp tablatures(%{} = legacy, nil) do
    legacy
    |> Map.new(fn {key, value} -> {to_string(key), value} end)
    |> Map.merge(%{"label" => nil, "tempo_hint" => nil})
    |> List.wrap()
    |> decode_tablatures("tablature")
  end

  defp tablatures(nil, list) when is_list(list), do: decode_tablatures(list, "tablatures")

  defp tablatures(nil, _),
    do: {blank_tablatures(), [list_problem("tablatures", {:invalid, nil, nil})]}

  defp tablatures(_, _), do: {blank_tablatures(), [tablature_problem()]}

  defp decode_tablatures(list, field) do
    case Tablature.decode_list_at(
           list |> Enum.map(&stringify/1),
           team_max(:tablatures_per_exercise)
         ) do
      {:ok, tablatures} -> {tablatures, []}
      {:error, _} when field == "tablature" -> {blank_tablatures(), [tablature_problem()]}
      {:error, error} -> {blank_tablatures(), [list_problem(field, error)]}
    end
  end

  defp stringify(%{} = map), do: Map.new(map, fn {key, value} -> {to_string(key), value} end)
  defp stringify(other), do: other

  defp blank_tablatures, do: [Map.merge(Tablature.default(), %{label: nil, tempo_hint: nil})]

  defp list_problem(field, {:limit, _, _}),
    do:
      problem(
        field,
        "tablature_limit",
        "send 1 to #{team_max(:tablatures_per_exercise)} tablatures"
      )

  defp list_problem(field, {code, _name, position})
       when code in [:label_required, :label_too_long],
       do:
         problem(
           field,
           "tablature_label",
           "tablature #{position} needs a label of 1–40 characters"
         )

  defp list_problem(field, {:label_duplicate, _name, position}),
    do:
      problem(
        field,
        "tablature_label_duplicate",
        "tablature #{position} repeats the label of an earlier tablature"
      )

  defp list_problem(field, {:tempo_hint_range, _name, position}),
    do:
      problem(
        field,
        "tablature_tempo_hint",
        "tablature #{position} needs a tempo hint that is a whole number from 40 to 240"
      )

  defp list_problem(field, {:invalid_named, _name, position}),
    do: problem(field, "tablature_invalid", "tablature #{position} is not valid")

  defp list_problem(field, {:invalid, _, _}),
    do: problem(field, "tablature_invalid", "tablature is not valid")

  defp tablature_problem,
    do: problem("tablature", "tablature_invalid", "tablature is not valid")

  defp fretboard(nil), do: {nil, []}

  defp fretboard(%{} = raw) do
    case Fretboard.decode(raw) do
      {:ok, config} -> {Fretboard.normalize(config), []}
      :error -> {nil, [fretboard_problem()]}
    end
  end

  defp fretboard(_), do: {nil, [fretboard_problem()]}

  defp fretboard_problem,
    do: problem("fretboard", "fretboard_invalid", "fretboard diagram is not valid")

  defp label_mode(nil), do: {"notes", []}
  defp label_mode(mode) when mode in ["notes", "intervals"], do: {mode, []}

  defp label_mode(_) do
    {"notes",
     [
       problem(
         "chord_label_mode",
         "chord_label_mode_invalid",
         "chord_label_mode must be notes or intervals"
       )
     ]}
  end

  defp chords(nil), do: {[], []}

  defp chords(raw) when is_list(raw) do
    case Chords.decode(raw) do
      {:ok, chords} -> {Chords.normalize(chords), []}
      {:error, :limit} -> {[], [problem("chords", "chords_limit", "send at most 12 chords")]}
      {:error, _} -> {[], [chords_problem()]}
    end
  end

  defp chords(_), do: {[], [chords_problem()]}

  defp chords_problem, do: problem("chords", "chords_invalid", "chords are not valid")

  # --- clips and audio items ------------------------------------------------------------

  defp entries(nil, _field, _fun), do: {[], []}

  defp entries(list, field, fun) when is_list(list) do
    max = entries_max(field)

    {valid, problems} =
      list
      |> Enum.take(max)
      |> Enum.with_index()
      |> Enum.map(fn {entry, index} -> fun.(entry, "#{field}.#{index}") end)
      |> Enum.unzip()

    limit =
      if length(list) > max,
        do: [list_problem(field)],
        else: []

    {Enum.reject(valid, &is_nil/1), limit ++ List.flatten(problems)}
  end

  defp entries(_, field, _fun), do: {[], [list_problem(field)]}

  defp list_problem("clips"),
    do:
      problem(
        "clips",
        "clips_invalid",
        "send a list of at most #{team_max(:clips_per_exercise)} clips"
      )

  defp list_problem("audio_items"),
    do:
      problem(
        "audio_items",
        "audio_items_invalid",
        "send a list of at most #{team_max(:audio_links_per_exercise)} audio items"
      )

  defp entries_max("clips"), do: team_max(:clips_per_exercise)
  defp entries_max("audio_items"), do: team_max(:audio_links_per_exercise)

  # Team content is always held to the Pro entry (FR-017); its maxima are integers.
  defp team_max(key), do: Entitlements.limit(Entitlements.team_content(), key)

  defp clip(%{} = entry, path) do
    {link_id, link_problems} =
      case YouTubeLink.video_id(get(entry, "url")) do
        {:ok, id} ->
          {id, []}

        {:error, _} ->
          {nil, [problem(path <> ".url", "link_invalid", "not a recognized YouTube link")]}
      end

    shape = shape_problems(entry, path, @clip_keys)

    attrs =
      attrs(entry, [:start_seconds, :end_seconds, :name, :loop], shape)
      |> put_if(:video_id, link_id)

    changeset = VideoClip.changeset(%VideoClip{}, attrs, 0)

    problems = shape ++ link_problems ++ changeset_problems(changeset, path)
    finish(problems, changeset, [:video_id, :start_seconds, :end_seconds, :name, :loop])
  end

  defp clip(_entry, path), do: {nil, [entry_problem(path)]}

  defp audio(%{} = entry, path) do
    {kind, kind_problems} =
      case get(entry, "kind") do
        nil ->
          {:backing, []}

        value when is_binary(value) ->
          case Map.fetch(@kinds, value) do
            {:ok, kind} -> {kind, []}
            :error -> {nil, [kind_problem(path)]}
          end

        _ ->
          {nil, [kind_problem(path)]}
      end

    url = get(entry, "url")

    url_problems =
      if is_binary(url),
        do: [],
        else: [problem(path <> ".url", "link_invalid", audio_link_message())]

    shape = shape_problems(entry, path, @audio_keys)

    attrs =
      entry
      |> attrs([:start_seconds, :end_seconds, :name, :loop], shape)
      |> put_if(:url, if(is_binary(url), do: url))
      |> put_if(:kind, kind)

    changeset = AudioItem.changeset(%AudioItem{}, attrs, 0)

    problems = shape ++ kind_problems ++ url_problems ++ changeset_problems(changeset, path)
    finish(problems, changeset, [:url, :start_seconds, :end_seconds, :name, :kind, :loop])
  end

  defp audio(_entry, path), do: {nil, [entry_problem(path)]}

  defp kind_problem(path),
    do: problem(path <> ".kind", "kind_invalid", "must be backing or reference")

  defp audio_link_message, do: "must be a complete https link of at most 2,048 characters"

  defp entry_problem(path), do: problem(path, "item_invalid", "must be an object")

  # Unknown keys and the JSON types of `start_seconds`, `end_seconds`, `name` and `loop`.
  defp shape_problems(entry, path, allowed) do
    unknown =
      entry
      |> Map.keys()
      |> Enum.map(&to_string/1)
      |> Enum.reject(&(&1 in allowed))
      |> Enum.sort()
      |> Enum.map(&problem("#{path}.#{&1}", "field_unknown", "unknown field"))

    times =
      for key <- ["start_seconds", "end_seconds"],
          value = get(entry, key),
          not is_integer(value) do
        problem(
          "#{path}.#{key}",
          "time_invalid",
          "must be a whole number of seconds 0–43,200"
        )
      end

    name =
      case get(entry, "name") do
        nil -> []
        name when is_binary(name) -> []
        _ -> [problem(path <> ".name", "item_invalid", "must be text")]
      end

    loop =
      case get(entry, "loop") do
        nil -> []
        loop when is_boolean(loop) -> []
        _ -> [problem(path <> ".loop", "loop_invalid", "must be true or false")]
      end

    unknown ++ times ++ name ++ loop
  end

  # Only the fields whose JSON shape is already valid reach the changeset.
  defp attrs(entry, fields, shape_problems) do
    bad =
      MapSet.new(shape_problems, fn %{field: field} ->
        field |> String.split(".") |> List.last()
      end)

    for field <- fields,
        key = Atom.to_string(field),
        not MapSet.member?(bad, key),
        value = get(entry, key),
        into: %{} do
      {field, value}
    end
  end

  defp put_if(map, _key, nil), do: map
  defp put_if(map, key, value), do: Map.put(map, key, value)

  defp changeset_problems(changeset, path) do
    for {field, {message, _}} <- changeset.errors do
      case field do
        :url ->
          problem_for_link(path, :url)

        :video_id ->
          problem_for_link(path, :video_id)

        :name ->
          problem(path <> ".name", "name_too_long", "name exceeds 100 characters")

        :end_seconds ->
          if String.ends_with?(message, "end_after_start"),
            do: problem(path <> ".end_seconds", "end_after_start", "end must be after start"),
            else: time_problem(path, "end_seconds")

        :start_seconds ->
          time_problem(path, "start_seconds")

        _ ->
          problem(path <> "." <> to_string(field), "item_invalid", "is not valid")
      end
    end
  end

  defp problem_for_link(path, :url),
    do: problem(path <> ".url", "link_invalid", audio_link_message())

  defp problem_for_link(path, :video_id),
    do: problem(path <> ".url", "link_invalid", "not a recognized YouTube link")

  defp time_problem(path, key),
    do: problem("#{path}.#{key}", "time_invalid", "must be a whole number of seconds 0–43,200")

  # One problem per field path; a changeset error on a field already reported by the shape
  # or link checks is dropped.
  defp finish(problems, changeset, fields) do
    problems = Enum.uniq_by(problems, & &1.field)

    case problems do
      [] -> {changeset |> Ecto.Changeset.apply_changes() |> Map.take(fields), []}
      _ -> {nil, problems}
    end
  end

  defp problem(field, code, message), do: %{field: field, code: code, message: message}

  defp get(map, key) when is_map(map) do
    Enum.find_value(map, fn {k, value} -> if to_string(k) == key, do: {value} end)
    |> case do
      {value} -> value
      nil -> nil
    end
  end
end
