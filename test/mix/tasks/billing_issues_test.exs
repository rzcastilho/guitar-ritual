defmodule Mix.Tasks.BillingIssuesTest do
  use Fretmonk.DataCase, async: false

  import Fretmonk.AccountsFixtures, only: [user_fixture: 0]

  alias Fretmonk.Billing

  setup do
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)
    :ok
  end

  defp run(args) do
    Mix.Task.rerun("billing.issues", args)
    for {:mix_shell, :info, [line]} <- drain(), do: line
  end

  defp drain do
    receive do
      message -> [message | drain()]
    after
      0 -> []
    end
  end

  test "prints kind, time, account id, reference, amount and currency, one line per issue" do
    user = user_fixture()

    Billing.record_issue(%{
      kind: :mismatch,
      user_id: user.id,
      provider_ref: "in_1",
      amount: 499,
      currency: :usd
    })

    Billing.record_issue(%{kind: :forged, provider_ref: "evt_9"})

    lines = run([])

    assert length(lines) == 2
    assert Enum.any?(lines, &(&1 =~ ~r/^mismatch\t.+\t#{user.id}\tin_1\t499\tusd$/))
    assert Enum.any?(lines, &(&1 =~ ~r/^forged\t.+\t-\tevt_9\t-\t-$/))
  end

  test "never prints an email address or card data" do
    user = user_fixture()
    Billing.record_issue(%{kind: :refund, user_id: user.id, provider_ref: "in_1", amount: 1})

    refute Enum.any?(run([]), &(&1 =~ "@"))
  end

  test "--kind keeps one kind" do
    Billing.record_issue(%{kind: :refund, provider_ref: "a"})
    Billing.record_issue(%{kind: :forged, provider_ref: "b"})

    assert [line] = run(["--kind", "forged"])
    assert line =~ "forged"
  end

  test "--since keeps issues from that day on" do
    Billing.record_issue(%{kind: :refund, provider_ref: "a"})

    assert [_] = run(["--since", Date.to_iso8601(Date.utc_today())])
    assert [] = run(["--since", Date.to_iso8601(Date.add(Date.utc_today(), 1))])
  end

  test "a bad date or kind is refused" do
    assert_raise Mix.Error, ~r/--since/, fn -> run(["--since", "yesterday"]) end
    assert_raise Mix.Error, ~r/--kind/, fn -> run(["--kind", "nope"]) end
  end
end
