defmodule Fretmonk.Repo.Migrations.AddRegionToExerciseFretboards do
  use Ecto.Migration

  def up do
    execute """
    UPDATE exercises
    SET fretboard = fretboard || '{"region":{"kind":"whole","from":0,"to":17,"shape":"E","position":1}}'::jsonb
    WHERE fretboard IS NOT NULL AND NOT (fretboard ? 'region')
    """
  end

  def down do
    execute """
    UPDATE exercises
    SET fretboard = fretboard - 'region'
    WHERE fretboard IS NOT NULL AND fretboard ? 'region'
    """
  end
end
