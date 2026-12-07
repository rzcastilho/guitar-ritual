defmodule GuitarRitual.ExercisesFixtures do
  @moduledoc "Test helpers for creating exercises."

  alias GuitarRitual.Accounts.Scope
  alias GuitarRitual.Exercises

  import GuitarRitual.AccountsFixtures, only: [user_fixture: 0]

  @doc "A scope for a freshly created user."
  def scope_fixture(user \\ user_fixture()),
    do: %Scope{user: user, session_id: Ecto.UUID.generate()}

  def valid_exercise_attrs(attrs \\ %{}) do
    Enum.into(attrs, %{
      name: "Exercise #{System.unique_integer([:positive])}",
      category: :technique,
      default_duration_minutes: 15,
      default_start_bpm: 60,
      default_target_bpm: 120,
      instructions: ""
    })
  end

  def exercise_fixture(%Scope{} = scope, attrs \\ %{}) do
    {:ok, exercise, _warnings} = Exercises.create_exercise(scope, valid_exercise_attrs(attrs))
    exercise
  end

  @doc "Creates `count` exercises named `<prefix> 001`, `<prefix> 002`, …"
  def exercise_fixtures(%Scope{} = scope, count, prefix \\ "Exercise") do
    for n <- 1..count//1 do
      number = n |> Integer.to_string() |> String.pad_leading(3, "0")
      exercise_fixture(scope, %{name: "#{prefix} #{number}"})
    end
  end
end
