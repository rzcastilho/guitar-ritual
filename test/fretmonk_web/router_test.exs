defmodule FretmonkWeb.RouterTest do
  use ExUnit.Case, async: true

  @routes FretmonkWeb.Router.__routes__()

  # spec 072, US2-8: nobody reaches the opening action from the product.
  test "no route reaches the opening and closing action" do
    refute Enum.any?(@routes, &(&1.plug == Fretmonk.Billing.Launch))
    refute Enum.any?(@routes, &(&1.plug == FretmonkWeb.LaunchController))
  end

  test "every test-support route sits under the compiled-only /__test__ scope" do
    for %{plug: FretmonkWeb.TestSupportController, path: path} <- @routes do
      assert String.starts_with?(path, "/__test__/"), "#{path} is outside the test scope"
    end
  end
end
