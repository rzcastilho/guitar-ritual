defmodule GuitarRitual.Practice.Fact do
  @moduledoc """
  Decodes and validates one pending fact sent by the device (practice-protocol.md § 2,
  data-model.md §§ 1 and 5).

  Returns `{:ok, fact}` with atom keys and typed values, or `{:invalid, field}` naming the
  first offending part. Nothing is logged: payloads hold block ids and timings.
  """

  @kinds %{
    "day_state" => :day_state,
    "block_completed" => :block_completed,
    "block_restarted" => :block_restarted,
    "session_completed" => :session_completed
  }
  @state_kinds ~w(day_state block_completed block_restarted)
  @max_state_blocks 60
  @max_remaining_ms 7_200_000
  @max_session_blocks 30
  @date_floor ~D[2026-01-01]

  @type fact :: %{
          required(:kind) => atom,
          required(:date) => Date.t(),
          required(:weekday) => 1..7,
          required(:plan_id) => binary | nil,
          optional(:state) => map,
          optional(:block_id) => binary,
          optional(:session_id) => binary,
          optional(:blocks) => [%{block_id: binary, duration_minutes: pos_integer}]
        }

  @doc "Decodes `map`; `{:invalid, field}` with field in `:kind | :date | :weekday | :state | :block_id | :session_id | :blocks`."
  @spec decode(term) :: {:ok, fact} | {:invalid, atom}
  def decode(%{"kind" => kind} = map) when is_map_key(@kinds, kind) do
    with {:ok, date} <- cast_date(Map.get(map, "date")),
         {:ok, weekday} <- cast_weekday(Map.get(map, "weekday")),
         {:ok, rest} <- decode_kind(kind, map) do
      {:ok,
       Map.merge(rest, %{
         kind: Map.fetch!(@kinds, kind),
         date: date,
         weekday: weekday,
         plan_id: cast_optional_uuid(Map.get(map, "plan_id"))
       })}
    end
  end

  def decode(_), do: {:invalid, :kind}

  defp decode_kind("session_completed", map) do
    with {:ok, session_id} <- cast_uuid(Map.get(map, "session_id"), :session_id),
         {:ok, blocks} <- cast_session_blocks(Map.get(map, "blocks")) do
      {:ok, %{session_id: session_id, blocks: blocks}}
    end
  end

  defp decode_kind(kind, map) when kind in @state_kinds do
    with {:ok, state} <- cast_state(Map.get(map, "state")),
         {:ok, block_id} <- cast_block_id(kind, Map.get(map, "block_id")) do
      {:ok, Map.merge(%{state: state}, block_id)}
    end
  end

  defp cast_block_id("day_state", _), do: {:ok, %{}}

  defp cast_block_id(_kind, value) do
    with {:ok, id} <- cast_uuid(value, :block_id), do: {:ok, %{block_id: id}}
  end

  defp cast_date(value) when is_binary(value) do
    with {:ok, date} <- Date.from_iso8601(value),
         true <- Date.compare(date, @date_floor) != :lt,
         true <- Date.compare(date, Date.add(Date.utc_today(), 1)) != :gt do
      {:ok, date}
    else
      _ -> {:invalid, :date}
    end
  end

  defp cast_date(_), do: {:invalid, :date}

  defp cast_weekday(value) when is_integer(value) and value in 1..7, do: {:ok, value}
  defp cast_weekday(_), do: {:invalid, :weekday}

  defp cast_state(%{"blocks" => blocks, "saved_at" => saved_at} = state)
       when is_map(blocks) and map_size(blocks) <= @max_state_blocks do
    with {:ok, saved_at} <- cast_saved_at(saved_at),
         {:ok, focus} <- cast_focus(Map.get(state, "focus_block_id")),
         {:ok, blocks} <- cast_state_blocks(blocks) do
      {:ok, %{focus_block_id: focus, blocks: blocks, saved_at: saved_at}}
    end
  end

  defp cast_state(_), do: {:invalid, :state}

  defp cast_saved_at(value) when is_binary(value) do
    case DateTime.from_iso8601(value) do
      # JavaScript sends milliseconds; the column is microsecond precision.
      {:ok, datetime, _offset} ->
        {:ok, %{datetime | microsecond: {elem(datetime.microsecond, 0), 6}}}

      _ ->
        {:invalid, :state}
    end
  end

  defp cast_saved_at(_), do: {:invalid, :state}

  defp cast_focus(nil), do: {:ok, nil}

  defp cast_focus(value) do
    case Ecto.UUID.cast(value) do
      {:ok, uuid} -> {:ok, uuid}
      :error -> {:invalid, :state}
    end
  end

  defp cast_state_blocks(blocks) do
    Enum.reduce_while(blocks, {:ok, %{}}, fn
      {key, %{"remaining_ms" => ms, "completed" => completed} = entry}, {:ok, acc}
      when is_integer(ms) and ms >= 0 and ms <= @max_remaining_ms and is_boolean(completed) and
             map_size(entry) == 2 ->
        case Ecto.UUID.cast(key) do
          {:ok, uuid} ->
            {:cont, {:ok, Map.put(acc, uuid, %{"remaining_ms" => ms, "completed" => completed})}}

          :error ->
            {:halt, {:invalid, :state}}
        end

      _other, _acc ->
        {:halt, {:invalid, :state}}
    end)
  end

  defp cast_session_blocks(blocks)
       when is_list(blocks) and blocks != [] and length(blocks) <= @max_session_blocks do
    blocks
    |> Enum.reduce_while({:ok, []}, fn
      %{"block_id" => id, "duration_minutes" => minutes}, {:ok, acc}
      when is_integer(minutes) and minutes in 5..120//5 ->
        case Ecto.UUID.cast(id) do
          {:ok, uuid} -> {:cont, {:ok, [%{block_id: uuid, duration_minutes: minutes} | acc]}}
          :error -> {:halt, {:invalid, :blocks}}
        end

      _other, _acc ->
        {:halt, {:invalid, :blocks}}
    end)
    |> case do
      {:ok, list} ->
        list = Enum.reverse(list)

        if list |> Enum.map(& &1.block_id) |> Enum.uniq() |> length() == length(list),
          do: {:ok, list},
          else: {:invalid, :blocks}

      invalid ->
        invalid
    end
  end

  defp cast_session_blocks(_), do: {:invalid, :blocks}

  defp cast_uuid(value, field) do
    case Ecto.UUID.cast(value) do
      {:ok, uuid} -> {:ok, uuid}
      :error -> {:invalid, field}
    end
  end

  defp cast_optional_uuid(value) do
    case Ecto.UUID.cast(value) do
      {:ok, uuid} -> uuid
      :error -> nil
    end
  end
end
