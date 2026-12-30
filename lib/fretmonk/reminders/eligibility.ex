defmodule Fretmonk.Reminders.Eligibility do
  @moduledoc """
  Whether today's reminder has anything to say (research R-08): the blocks of the active plans on
  today's weekday, and whether every one of them is already completed in the day's state.

  Completion is read per block from `practice_day_states` for `(user_id, date, weekday)`; a block
  with no entry, or `completed: false`, is not completed. `practice_sessions` is not consulted.
  """
  import Ecto.Query

  alias Fretmonk.Plans
  alias Fretmonk.Practice.DayState
  alias Fretmonk.Repo

  @type plan_summary :: %{name: String.t(), blocks: non_neg_integer(), minutes: non_neg_integer()}
  @type result ::
          :no_blocks
          | :complete
          | {:remind,
             %{plans: [plan_summary()], blocks: pos_integer(), minutes: non_neg_integer()}}

  @doc """
  The outcome for the account on `date` (its local date) practicing `weekday` (1 = Monday).
  Totals of a `:remind` count every block of today, completed or not.
  """
  @spec today(Ecto.UUID.t(), Date.t(), 1..7) :: result()
  def today(user_id, %Date{} = date, weekday) do
    case Plans.reminder_day_blocks(user_id, weekday) do
      [] ->
        :no_blocks

      groups ->
        completed = completed_block_ids(user_id, date, weekday)
        block_ids = for group <- groups, block <- group.blocks, do: block.id

        if Enum.all?(block_ids, &MapSet.member?(completed, &1)),
          do: :complete,
          else: {:remind, summary(groups)}
    end
  end

  defp summary(groups) do
    plans =
      Enum.map(groups, fn group ->
        %{
          name: group.name,
          blocks: length(group.blocks),
          minutes: group.blocks |> Enum.map(& &1.duration_minutes) |> Enum.sum()
        }
      end)

    %{
      plans: plans,
      blocks: plans |> Enum.map(& &1.blocks) |> Enum.sum(),
      minutes: plans |> Enum.map(& &1.minutes) |> Enum.sum()
    }
  end

  defp completed_block_ids(user_id, date, weekday) do
    blocks =
      Repo.one(
        from(s in DayState,
          where: s.user_id == ^user_id and s.date == ^date and s.weekday == ^weekday,
          select: s.blocks
        ),
        log: false
      ) || %{}

    for {id, %{"completed" => true}} <- blocks, into: MapSet.new(), do: id
  end
end
