defmodule Fretmonk.MigrationsTest do
  use Fretmonk.DataCase, async: true

  # The rename must not touch history: same files, same versions (feature 020, data-model § 1).
  @versions ~w(
    20261207170715 20261207220303 20261207220306 20261207230108 20261208001410
    20261208011352 20261208035954 20261208124538 20261208135747 20261208220614
    20261209181257 20261209193001 20261209205634
  )

  test "the migration files keep their versions" do
    found =
      "priv/repo/migrations/*.exs"
      |> Path.wildcard()
      |> Enum.map(&(&1 |> Path.basename() |> String.split("_", parts: 2) |> hd()))
      |> Enum.sort()

    assert found == @versions
  end

  test "every migration is applied" do
    migrations = Ecto.Migrator.migrations(Fretmonk.Repo)

    assert migrations
           |> Enum.map(fn {_status, version, _name} -> to_string(version) end)
           |> Enum.sort() ==
             @versions

    assert Enum.all?(migrations, fn {status, _, _} -> status == :up end)
  end
end
