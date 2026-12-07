defmodule GuitarRitual.HealthTest do
  use GuitarRitual.DataCase, async: false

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
    previous = Application.get_env(:guitar_ritual, :health_checker)
    on_exit(fn -> Application.put_env(:guitar_ritual, :health_checker, previous) end)
    :ok
  end

  defp use_checker(mod), do: Application.put_env(:guitar_ritual, :health_checker, mod)

  test "up with the real database" do
    use_checker(GuitarRitual.Health)
    assert GuitarRitual.Health.check() == :up
  end

  test "down when the checker fails or raises" do
    use_checker(Failing)
    assert GuitarRitual.Health.check() == :down
    use_checker(Raising)
    assert GuitarRitual.Health.check() == :down
  end

  test "down within the 3 s budget when the checker is slow" do
    use_checker(Slow)
    {micros, result} = :timer.tc(&GuitarRitual.Health.check/0)
    assert result == :down
    assert micros < 5_000_000
  end
end
