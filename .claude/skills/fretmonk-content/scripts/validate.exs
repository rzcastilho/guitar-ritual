# Offline check of a team content file with the app's own validators (no server, no database).
#
#     mix run --no-start .claude/skills/fretmonk-content/scripts/validate.exs FILE [--known FILE]...
#
# FILE holds `templates` and/or `plans`. A plan block may reference a template of FILE or of any
# `--known` file; without `--known`, every other `priv/content/*.json` counts as known (the
# starter content is assumed to be loaded on the server). Exits 1 on any error.

alias Fretmonk.Gallery.PlanInput
alias Fretmonk.Templates.Input

{opts, rest} = OptionParser.parse!(System.argv(), strict: [known: :keep])

file =
  case rest do
    [file] -> file
    _ -> Mix.raise("usage: validate.exs FILE [--known FILE]...")
  end

read = fn path -> path |> File.read!() |> Jason.decode!() end
raw = File.read!(file)
body = Jason.decode!(raw)

known_files =
  case Keyword.get_values(opts, :known) do
    [] -> Path.wildcard("priv/content/*.json") -- [Path.relative_to_cwd(file)]
    given -> given
  end

# Only a template with a `pt` name is visible to plans.
pt_keys = fn content ->
  for t <- Map.get(content, "templates", []),
      is_map(t),
      is_binary(get_in(t, ["texts", "pt", "name"])),
      do: t["key"]
end

templates = Map.get(body, "templates", [])
plans = Map.get(body, "plans", [])
visible = MapSet.new(pt_keys.(body) ++ Enum.flat_map(known_files, &pt_keys.(read.(&1))))

print = fn section, errors ->
  for e <- errors do
    IO.puts("ERROR #{section} #{e.key || "item #{e.index}"} #{e.field} #{e.code}: #{e.message}")
  end

  length(errors)
end

unknown = Map.keys(body) -- ["templates", "plans"]
for key <- unknown, do: IO.puts("ERROR request #{key} field_unknown: unknown field")

size_errors =
  if byte_size(raw) > 1_000_000 do
    IO.puts(
      "ERROR request body_too_large: #{byte_size(raw)} bytes, limit 1000000; split the file"
    )

    1
  else
    0
  end

empty_errors =
  if templates == [] and plans == [] do
    IO.puts("ERROR request content_required: send templates and/or plans")
    1
  else
    0
  end

template_errors =
  case templates != [] && Input.validate_batch(body) do
    {:error, errors} -> print.("templates", errors)
    _ -> 0
  end

plan_errors =
  case plans != [] && PlanInput.validate_batch(body, visible) do
    {:error, errors} -> print.("plans", errors)
    _ -> 0
  end

# Material consistency: the server checks each material on its own; here the materials of one
# template are checked against each other, in the template's tuning. Only run on a structurally
# valid file. Every mismatch is an error: a diagram that hides the notes the tab plays, or a grip
# that sounds another chord than its name, teaches the wrong thing.
alias Fretmonk.Exercises.Fretboard

note_names = ~w(C C# D D# E F F# G G# A A# B)
pc_of_name = note_names |> Enum.with_index() |> Map.new()
name_of = fn pc -> Enum.at(note_names, Integer.mod(pc, 12)) end

open_pcs = fn
  "drop_d" -> %{6 => 2, 5 => 9, 4 => 2, 3 => 7, 2 => 11, 1 => 4}
  "half_step_down" -> %{6 => 3, 5 => 8, 4 => 1, 3 => 6, 2 => 10, 1 => 3}
  _ -> %{6 => 4, 5 => 9, 4 => 2, 3 => 7, 2 => 11, 1 => 4}
end

# Tones and omittable tones per chord variation (mirrors `@variation_tones` in
# lib/fretmonk/exercises/chords.ex).
variation_tones = %{
  "maj" => {[0, 4, 7], []},
  "m" => {[0, 3, 7], []},
  "7" => {[0, 4, 7, 10], [7]},
  "maj7" => {[0, 4, 7, 11], [7]},
  "m7" => {[0, 3, 7, 10], [7]},
  "sus2" => {[0, 2, 7], []},
  "sus4" => {[0, 5, 7], []},
  "6" => {[0, 4, 7, 9], [7]},
  "m6" => {[0, 3, 7, 9], [7]},
  "add9" => {[0, 4, 7, 2], []},
  "9" => {[0, 4, 7, 10, 2], [7]},
  "dim" => {[0, 3, 6], []},
  "m7b5" => {[0, 3, 6, 10], []},
  "dim7" => {[0, 3, 6, 9], []},
  "aug" => {[0, 4, 8], []},
  "5" => {[0, 7], []}
}

pcs_text = fn pcs -> pcs |> Enum.sort() |> Enum.map_join(" ", name_of) end

material_errors = fn t ->
  open = open_pcs.(t["tuning"])
  pc = fn string, fret -> Integer.mod(open[string] + fret, 12) end
  fb = t["fretboard"]
  chords = t["chords"] || []

  tabs =
    case t do
      %{"tablatures" => list} when is_list(list) -> Enum.map(list, &{"[#{&1["label"]}] ", &1})
      %{"tablature" => tab} when is_map(tab) -> [{"", tab}]
      _ -> []
    end

  # What the diagram draws: {shown?(string, fret), description}.
  diagram =
    cond do
      fb == nil ->
        nil

      fb["mode"] == "manual" ->
        marks = MapSet.new(fb["marks"] || [], &{&1["string"], &1["fret"]})

        {fn
           :top, _ -> true
           s, f -> MapSet.member?(marks, {s, f})
         end, nil, "the diagram's marks"}

      true ->
        ref = if fb["mode"] == "both", do: fb["chord_root"], else: fb["root"]

        shown =
          fb
          |> Fretboard.base()
          |> MapSet.union(MapSet.new(fb["extras"]))
          |> MapSet.new(&Integer.mod(&1 + ref, 12))

        region = fb["region"] || Fretboard.default_region()

        frets =
          case region["kind"] do
            "whole" -> 0..17
            "frets" -> region["from"]..region["to"]
            # caged/nps windows depend on the shape; only the notes and strings are checked.
            _ -> 0..24
          end

        on? = fn s -> Enum.at(fb["strings"], s - 1) == true end

        {fn
           :top, _ -> frets.last >= 17
           s, f -> on?.(s) and f in frets and MapSet.member?(shown, pc.(s, f))
         end, shown, "the diagram (#{pcs_text.(shown)}, frets #{frets.first}-#{frets.last})"}
    end

  sounded = fn chord ->
    chord["strings"]
    |> Enum.with_index()
    |> Enum.flat_map(fn {st, i} ->
      string = 6 - i

      case st do
        %{"state" => "open"} -> [pc.(string, 0)]
        %{"state" => "fretted", "row" => row} -> [pc.(string, chord["starting_fret"] + row - 1)]
        _ -> []
      end
    end)
    |> MapSet.new()
  end

  tab_vs_diagram =
    for {label, tab} <- tabs, diagram != nil do
      {shown?, _, what} = diagram
      reaches_top? = shown?.(:top, nil)

      # A diagram draws frets 0-17; higher notes are skipped when the drawing reaches the 17th.
      missing =
        for [s, _pos, f, _] <- tab["notes"],
            f != "x",
            not (f > 17 and reaches_top?),
            not shown?.(s, f),
            uniq: true do
          "s#{s}f#{f}(#{name_of.(pc.(s, f))})"
        end

      if missing != [],
        do: "#{label}tab notes #{Enum.join(missing, ", ")} are not drawn by #{what}"
    end

  chord_names =
    for chord <- chords, is_binary(chord["root"]) do
      {tones, omit} = Map.fetch!(variation_tones, chord["variation"])
      root = pc_of_name[chord["root"]]
      all = MapSet.new(tones, &Integer.mod(&1 + root, 12))
      needed = MapSet.new(tones -- omit, &Integer.mod(&1 + root, 12))
      got = sounded.(chord)

      unless MapSet.subset?(got, all) and MapSet.subset?(needed, got),
        do:
          "chord #{chord["name"]} declares #{chord["root"]} #{chord["variation"]} " <>
            "(#{pcs_text.(all)}) but sounds #{pcs_text.(got)}"
    end

  chords_vs_diagram =
    case diagram do
      {_, %MapSet{} = shown, what} ->
        for chord <- chords,
            extra = MapSet.difference(sounded.(chord), shown),
            MapSet.size(extra) > 0 do
          "chord #{chord["name"]} sounds #{pcs_text.(extra)}, not in #{what}"
        end

      _ ->
        []
    end

  grip_sets = Enum.map(chords, sounded)

  tab_vs_chords =
    for {label, tab} <- tabs, chords != [] do
      stacks =
        tab["notes"]
        |> Enum.reject(fn [_, _, f, _] -> f == "x" end)
        |> Enum.group_by(fn [_, pos, _, _] -> pos end)
        |> Enum.filter(fn {_, notes} -> length(notes) >= 3 end)
        |> Enum.map(fn {pos, notes} ->
          {pos, MapSet.new(notes, fn [s, _, f, _] -> pc.(s, f) end)}
        end)
        |> Enum.reject(fn {_, set} -> set in grip_sets end)

      if stacks != [],
        do:
          "#{label}tab chords at slots #{Enum.map_join(stacks, ", ", fn {pos, set} -> "#{pos} (#{pcs_text.(set)})" end)} " <>
            "match none of the template's chords"
    end

  Enum.reject(tab_vs_diagram ++ chord_names ++ chords_vs_diagram ++ tab_vs_chords, &is_nil/1)
end

consistency_errors =
  if template_errors == 0 do
    templates
    |> Enum.flat_map(fn t -> Enum.map(material_errors.(t), &{t["key"], &1}) end)
    |> Enum.map(fn {key, msg} -> IO.puts("ERROR templates #{key} material_mismatch: #{msg}") end)
    |> length()
  else
    0
  end

# Not refused by the server, but each one changes what users see.
for t <- templates, is_map(t), is_map(t["texts"]) do
  missing = ["pt", "en"] -- Map.keys(t["texts"])
  if missing != [], do: IO.puts("WARN templates #{t["key"]}: no #{Enum.join(missing, ", ")} text")
end

for p <- plans, is_map(p), is_map(p["texts"]) do
  missing = ["pt", "en"] -- Map.keys(p["texts"])
  if "pt" in missing, do: IO.puts("WARN plans #{p["key"]}: no pt text, hidden from the gallery")
  if missing == ["en"], do: IO.puts("WARN plans #{p["key"]}: no en text")
end

for p <- plans, is_map(p), is_list(p["blocks"]) do
  days =
    p["blocks"]
    |> Enum.filter(&(is_map(&1) and is_integer(&1["day"]) and is_integer(&1["duration_minutes"])))
    |> Enum.group_by(& &1["day"], & &1["duration_minutes"])
    |> Enum.sort()

  summary = Enum.map_join(days, "  ", fn {day, minutes} -> "d#{day}=#{Enum.sum(minutes)}min" end)
  total = days |> Enum.flat_map(&elem(&1, 1)) |> Enum.sum()
  IO.puts("INFO plans #{p["key"]}: #{length(days)} days, #{total} min/week  #{summary}")
end

total =
  length(unknown) + size_errors + empty_errors + template_errors + plan_errors +
    consistency_errors

if total > 0 do
  IO.puts("#{total} error(s) in #{file}")
  System.halt(1)
else
  IO.puts("OK #{file}: #{length(templates)} template(s), #{length(plans)} plan(s)")
end
