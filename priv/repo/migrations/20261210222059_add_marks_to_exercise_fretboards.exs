defmodule Fretmonk.Repo.Migrations.AddMarksToExerciseFretboards do
  use Ecto.Migration

  def up do
    execute """
    UPDATE exercises
    SET fretboard = fretboard || '{"marks":[],"name":""}'::jsonb
    WHERE fretboard IS NOT NULL AND NOT (fretboard ? 'marks')
    """

    execute """
    UPDATE exercises
    SET fretboard = fretboard || '{"name":""}'::jsonb
    WHERE fretboard IS NOT NULL AND NOT (fretboard ? 'name')
    """
  end

  def down do
    execute """
    UPDATE exercises
    SET fretboard = fretboard - 'marks' - 'name'
    WHERE fretboard IS NOT NULL AND (fretboard ? 'marks' OR fretboard ? 'name')
    """
  end
end
