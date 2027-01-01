defmodule Fretmonk.LaunchHelpersTest do
  use Fretmonk.DataCase, async: true
  use Oban.Testing, repo: Fretmonk.Repo

  import Fretmonk.LaunchHelpers

  alias Fretmonk.Billing.Workers.EndPaidPeriods

  test "emails_sent/0 takes the delivered emails once" do
    Swoosh.Adapters.Test.deliver(Swoosh.Email.new(to: "a@example.com", subject: "one"), [])
    Swoosh.Adapters.Test.deliver(Swoosh.Email.new(to: "b@example.com", subject: "two"), [])

    assert [%{subject: "one"}, %{subject: "two"}] = emails_sent()
    assert emails_sent() == []
  end

  test "enqueued_count/2 counts the waiting jobs, optionally by args" do
    assert enqueued_count(EndPaidPeriods) == 0

    Oban.insert!(EndPaidPeriods.new(%{"n" => 1}))
    Oban.insert!(EndPaidPeriods.new(%{"n" => 2}))

    assert enqueued_count(EndPaidPeriods) == 2
    assert enqueued_count(EndPaidPeriods, %{"n" => 2}) == 1
  end
end
