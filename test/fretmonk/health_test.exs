defmodule Fretmonk.HealthTest do
  use Fretmonk.DataCase, async: false

  defmodule Failing do
    def ping, do: :error
  end

  defmodule Raising do
    def ping, do: raise("db gone")
  end

  defmodule Slow do
    def ping do
      Process.sleep(10_000)
      :ok
    end
  end

  setup do
    previous = Application.get_env(:fretmonk, :health_checker)
    on_exit(fn -> Application.put_env(:fretmonk, :health_checker, previous) end)
    :ok
  end

  defp use_checker(mod), do: Application.put_env(:fretmonk, :health_checker, mod)

  test "up with the real database" do
    use_checker(Fretmonk.Health)
    assert Fretmonk.Health.check() == :up
  end

  test "down when the checker fails or raises" do
    use_checker(Failing)
    assert Fretmonk.Health.check() == :down
    use_checker(Raising)
    assert Fretmonk.Health.check() == :down
  end

  test "down within the 3 s budget when the checker is slow" do
    use_checker(Slow)
    {micros, result} = :timer.tc(&Fretmonk.Health.check/0)
    assert result == :down
    assert micros < 5_000_000
  end
end
