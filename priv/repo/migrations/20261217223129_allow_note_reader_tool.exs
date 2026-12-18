defmodule Fretmonk.Repo.Migrations.AllowNoteReaderTool do
  use Ecto.Migration

  def up do
    drop constraint(:plan_blocks, :plan_blocks_tools_valid)

    create constraint(:plan_blocks, :plan_blocks_tools_valid,
             check:
               "tools <@ ARRAY['metronome','tuner','fretboard_scales','recorder','note_reader']::text[]"
           )
  end

  def down do
    execute "UPDATE plan_blocks SET tools = array_remove(tools, 'note_reader') WHERE 'note_reader' = ANY(tools)"

    drop constraint(:plan_blocks, :plan_blocks_tools_valid)

    create constraint(:plan_blocks, :plan_blocks_tools_valid,
             check: "tools <@ ARRAY['metronome','tuner','fretboard_scales','recorder']::text[]"
           )
  end
end
