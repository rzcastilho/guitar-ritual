defmodule Fretmonk.Repo.Migrations.BackfillChordRoots do
  @moduledoc """
  Chords saved before the root/variation editor (042) have no `root`, so the box always shows
  notes and the Notas/Intervalos selector has no effect. Fills `root` and `variation` from the
  recognized shape on every exercise and in every publication snapshot. Chords whose shape is
  not recognized stay without a root.
  """
  use Ecto.Migration

  import Ecto.Query

  alias Fretmonk.Exercises.Chords

  def up do
    flush()

    from(e in "exercises",
      where:
        fragment(
          "EXISTS (SELECT 1 FROM jsonb_array_elements(?) c WHERE c->>'root' IS NULL)",
          e.chords
        ),
      select: {e.id, e.chords}
    )
    |> repo().all()
    |> Enum.each(fn {id, chords} ->
      filled = Chords.backfill_roots(chords)

      if filled != chords do
        from(e in "exercises", where: e.id == ^id)
        |> repo().update_all(set: [chords: filled])
      end
    end)

    from(p in "publications", select: {p.id, p.content})
    |> repo().all()
    |> Enum.each(fn {id, content} ->
      filled = backfill_document(content)

      if filled != content do
        from(p in "publications", where: p.id == ^id)
        |> repo().update_all(set: [content: filled])
      end
    end)
  end

  # Roots stay: they are valid data and the old code ignores them when absent anyway.
  def down, do: :ok

  defp backfill_document(%{"exercises" => exercises} = document) when is_list(exercises) do
    %{document | "exercises" => Enum.map(exercises, &backfill_exercise/1)}
  end

  defp backfill_document(document), do: document

  defp backfill_exercise(%{"chords" => chords} = exercise) when is_list(chords),
    do: %{exercise | "chords" => Chords.backfill_roots(chords)}

  defp backfill_exercise(exercise), do: exercise
end
