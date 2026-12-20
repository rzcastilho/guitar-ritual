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

total = length(unknown) + size_errors + empty_errors + template_errors + plan_errors

if total > 0 do
  IO.puts("#{total} error(s) in #{file}")
  System.halt(1)
else
  IO.puts("OK #{file}: #{length(templates)} template(s), #{length(plans)} plan(s)")
end
