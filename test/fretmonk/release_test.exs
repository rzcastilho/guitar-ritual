defmodule Fretmonk.ReleaseTest do
  # Switches the sales state, a singleton row
  use Fretmonk.DataCase, async: false

  import ExUnit.CaptureIO
  import Fretmonk.AccountsFixtures

  alias Fretmonk.Billing.{Sales, Trial}
  alias Fretmonk.Release

  @opts [by: "Ana", terms_published: true, test_purchase_passed: true]

  setup do
    Sales.put(false, "test")
    :ok
  end

  test "open_sales/1 opens, prints the counts and is safe to run again" do
    user_fixture()
    user_fixture()

    out = capture_io(fn -> assert :ok = Release.open_sales(@opts) end)
    assert out =~ ~r/^Sales opened at \d{4}-\d\d-\d\dT[\d:]+Z \(open\)\. Trials granted: 2\. /
    assert out =~ "Trials resumed: 0. Announcement emails queued: 2."
    assert Sales.open?()

    out = capture_io(fn -> assert :ok = Release.open_sales(@opts) end)
    assert out =~ ~r/^Sales already open since \d{4}-/
    assert out =~ "Completed now: 0 trials, 0 emails."
    assert Repo.aggregate(Trial, :count) == 2
  end

  test "open_sales/1 names what is missing and changes nothing" do
    user_fixture()

    out =
      capture_io(fn ->
        assert {:error, :refused} = Release.open_sales(by: "Ana")
      end)

    assert out =~
             "Refused, nothing changed. Missing: terms_statement, test_purchase_statement."

    refute Sales.open?()
    assert Repo.aggregate(Trial, :count) == 0
  end

  test "close_sales/1 and sales_status/0 print the state" do
    user_fixture()
    capture_io(fn -> Release.open_sales(@opts) end)

    assert capture_io(fn -> Release.sales_status() end) =~ "Sales: open."
    assert capture_io(fn -> Release.sales_status() end) =~ "Trials: running 1"
    assert capture_io(fn -> Release.sales_status() end) =~ "Announcement emails: pending 1"

    assert capture_io(fn -> assert :ok = Release.close_sales(by: "Ana") end) =~
             ~r/^Sales closed at .* Trials paused: 1\./

    assert capture_io(fn -> Release.close_sales(by: "Ana") end) =~ "Sales already closed."
    assert capture_io(fn -> Release.sales_status() end) =~ "Sales: closed."
  end
end
