defmodule GuitarRitual.Gallery.PerformanceTest do
  use GuitarRitual.DataCase, async: false

  import GuitarRitual.AccountsFixtures
  import GuitarRitual.ExercisesFixtures, only: [scope_fixture: 1]

  alias GuitarRitual.Exercises.NameKey
  alias GuitarRitual.Gallery
  alias GuitarRitual.Gallery.{Level, ReadyPlan, Topic}
  alias GuitarRitual.Repo

  @moduletag :performance
  @budget_ms 200

  setup do
    now = DateTime.utc_now()
    levels = Level.values()
    topics = Topic.values()

    rows =
      for n <- 1..5000 do
        title = "Pentatônica plano #{n}"
        description = "Descrição #{n} escala"

        %{
          id: Ecto.UUID.generate(),
          team_key: "perf-#{n}",
          level: Enum.at(levels, rem(n, 3)),
          topics: [Enum.at(topics, rem(n, length(topics)))],
          listed: true,
          title: title,
          title_key: NameKey.normalize(title),
          description: description,
          search_text: NameKey.normalize(title <> " " <> description),
          study_days: 1,
          weekly_minutes: 30,
          content_digest: :crypto.hash(:sha256, title),
          published_at: DateTime.add(now, -n, :second),
          inserted_at: now,
          updated_at: now
        }
      end

    rows |> Enum.chunk_every(1000) |> Enum.each(&Repo.insert_all(ReadyPlan, &1))
    Repo.query!("ANALYZE gallery_plans")
    %{scope: scope_fixture(user_fixture())}
  end

  defp timed_ms(fun) do
    {micros, result} = :timer.tc(fun)
    {micros / 1000, result}
  end

  test "list and count stay inside the budget at 5,000 plans", %{scope: scope} do
    queries = [
      %{},
      %{"q" => "penta"},
      %{"q" => "pentatonica escala 42"},
      %{"level" => "beginner"},
      %{"topic" => "scales"},
      %{"q" => "plano", "level" => "advanced", "topic" => "rhythm"}
    ]

    for params <- queries do
      filters = Gallery.parse_filters(params)

      {list_ms, cards} = timed_ms(fn -> Gallery.list_plans(scope, filters, 0) end)
      {count_ms, total} = timed_ms(fn -> Gallery.count_plans(scope, filters) end)

      assert length(cards) <= 20
      assert total >= length(cards)
      assert list_ms < @budget_ms, "list #{inspect(params)} took #{list_ms} ms"
      assert count_ms < @budget_ms, "count #{inspect(params)} took #{count_ms} ms"
    end
  end
end
