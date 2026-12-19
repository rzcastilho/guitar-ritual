defmodule Fretmonk.Exercises.TablaturesMigrationTest do
  # The backfill SQL of `replace_tab_columns_with_tablatures` (data-model.md § 4) runs on a
  # temporary table shaped like `exercises` before the migration, so the old columns can be
  # filled with fixtures. The statements below are copied from the migration: keep them equal.
  use Fretmonk.DataCase, async: true

  alias Ecto.Adapters.SQL

  @backfill """
  UPDATE old_exercises SET tablatures = jsonb_build_array(
    jsonb_build_object(
      'label', NULL,
      'signature', tab_signature,
      'measures', tab_measures,
      'tempo_hint', NULL,
      'notes', tab_notes
    )
  )
  """

  @restore """
  UPDATE old_exercises SET
    tab_signature = tablatures->0->>'signature',
    tab_measures = (tablatures->0->>'measures')::integer,
    tab_notes = COALESCE(tablatures->0->'notes', '[]'::jsonb)
  """

  @written_notes ~s([{"string":3,"position":1,"fret":12,"muted":false,"technique":null},{"string":1,"position":17,"fret":7,"muted":false,"technique":"h"},{"string":6,"position":2,"fret":null,"muted":true,"technique":null}])

  @rows [
    {"standard", "4/4", 2, "[]"},
    {"drop_d", "3/4", 3, @written_notes},
    {"half_step_down", "6/8", 16, @written_notes},
    {"standard", "4/4", 1, @written_notes}
  ]

  setup do
    query!("CREATE TEMP TABLE old_exercises (
      id serial PRIMARY KEY, tuning text, tab_signature text, tab_measures integer,
      tab_notes jsonb, tablatures jsonb
    ) ON COMMIT DROP")

    for {tuning, signature, measures, notes} <- @rows do
      query!(
        "INSERT INTO old_exercises (tuning, tab_signature, tab_measures, tab_notes) VALUES ($1, $2, $3, $4::text::jsonb)",
        [tuning, signature, measures, notes]
      )
    end

    :ok
  end

  defp query!(sql, params \\ []), do: SQL.query!(Fretmonk.Repo, sql, params)

  defp old_rows,
    do:
      query!(
        "SELECT id, tuning, tab_signature, tab_measures, tab_notes FROM old_exercises ORDER BY id"
      ).rows

  test "every row gets exactly one unlabeled tablature holding the old signature, measures and notes" do
    before = old_rows()
    query!(@backfill)

    for [id, _tuning, signature, measures, notes] <- before do
      assert %{rows: [[tablatures]]} =
               query!("SELECT tablatures FROM old_exercises WHERE id = $1", [id])

      assert [tablature] = tablatures

      assert tablature == %{
               "label" => nil,
               "signature" => signature,
               "measures" => measures,
               "tempo_hint" => nil,
               "notes" => notes
             }
    end

    assert %{rows: [[0]]} =
             query!(
               "SELECT count(*) FROM old_exercises WHERE jsonb_array_length(tablatures) <> 1"
             )
  end

  test "the notes are copied unchanged, key for key" do
    query!(@backfill)

    assert %{rows: [[true]]} =
             query!("SELECT bool_and(tablatures->0->'notes' = tab_notes) FROM old_exercises")
  end

  test "after the backfill a written tablature counts as tablature in the library and a blank one does not" do
    before = for [id, _t, _s, _m, notes] <- old_rows(), do: {id, notes != []}
    query!(@backfill)

    # The predicate of `Tablature.has_tablature/1`, the one the library list selects.
    after_backfill =
      query!(
        "SELECT id, jsonb_path_exists(tablatures, '$[*].notes[0]') FROM old_exercises ORDER BY id"
      ).rows
      |> Enum.map(fn [id, has?] -> {id, has?} end)

    assert after_backfill == before
    assert Enum.any?(after_backfill, &(not elem(&1, 1)))
    assert Enum.any?(after_backfill, &elem(&1, 1))
  end

  test "the backfill leaves the tuning alone" do
    before = for [id, tuning | _] <- old_rows(), do: {id, tuning}
    query!(@backfill)
    assert for([id, tuning | _] <- old_rows(), do: {id, tuning}) == before
  end

  test "the backfilled value satisfies the shape constraint" do
    query!(@backfill)

    assert %{rows: [[0]]} =
             query!("""
             SELECT count(*) FROM old_exercises WHERE NOT (
               jsonb_typeof(tablatures) = 'array'
               AND jsonb_array_length(tablatures) BETWEEN 1 AND 8
               AND NOT jsonb_path_exists(tablatures, '$[*] ? (@.notes.size() > 1536)')
             )
             """)
  end

  test "down restores the old columns from the first tablature" do
    before = old_rows()
    query!(@backfill)

    # Edits made after the migration: only the first tablature goes back to the old columns.
    query!("""
    UPDATE old_exercises SET tablatures = tablatures || jsonb_build_array(
      jsonb_build_object('label', 'Extra', 'signature', '6/8', 'measures', 1, 'tempo_hint', 90, 'notes', '[]'::jsonb)
    )
    """)

    query!(
      "UPDATE old_exercises SET tab_signature = '4/4', tab_measures = 2, tab_notes = '[]'::jsonb"
    )

    query!(@restore)

    assert old_rows() == before
  end
end
