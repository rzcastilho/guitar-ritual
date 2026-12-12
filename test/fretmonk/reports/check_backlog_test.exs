defmodule Fretmonk.Reports.CheckBacklogTest do
  use Fretmonk.DataCase, async: false
  use Oban.Testing, repo: Fretmonk.Repo

  import ExUnit.CaptureLog
  import Fretmonk.AccountsFixtures, only: [user_fixture: 0]
  import Fretmonk.ReportsFixtures

  alias Fretmonk.Reports
  alias Fretmonk.Reports.{BacklogAlert, Report}
  alias Fretmonk.Reports.Workers.{CheckBacklog, ForwardReport}

  setup do
    id = :"backlog_capture_#{System.unique_integer([:positive])}"

    :ok =
      :logger.add_handler(id, __MODULE__, %{config: %{pid: self()}, filters: [], level: :error})

    on_exit(fn -> :logger.remove_handler(id) end)

    %{publication: reportable_publication_fixture()}
  end

  @doc false
  def log(%{meta: %{event: "report_backlog"}} = event, %{config: %{pid: pid}}),
    do: send(pid, {:logged, event})

  def log(_event, _config), do: :ok

  defp pending(publication, count, age_s \\ 0) do
    at = DateTime.add(DateTime.utc_now(), -age_s)
    for _ <- 1..count, do: report_fixture(user_fixture(), publication, inserted_at: at)
  end

  defp run, do: perform_job(CheckBacklog, %{})
  defp alerted_at, do: Repo.get!(BacklogAlert, 1).alerted_at

  test "ten pending reports raise exactly one alert with only count and age", %{publication: p} do
    pending(p, 10)

    assert :ok = run()
    assert_receive {:logged, %{meta: meta}}
    assert meta.alert == true
    assert meta.count == 10
    assert is_integer(meta.oldest_age_seconds)

    assert meta
           |> Map.keys()
           |> Enum.sort()
           |> Kernel.--([:time, :pid, :gl, :mfa, :file, :line, :domain, :erl_level, :application]) ==
             [:alert, :count, :event, :oldest_age_seconds]

    assert alerted_at()
    assert :ok = run()
    refute_receive {:logged, _}
  end

  test "nine young reports raise none", %{publication: p} do
    pending(p, 9)
    assert :ok = run()
    refute_receive {:logged, _}
    assert alerted_at() == nil
  end

  test "one report older than an hour raises one", %{publication: p} do
    pending(p, 1, 3_700)
    assert :ok = run()
    assert_receive {:logged, %{meta: %{count: 1}}}
  end

  test "re-arms only after both values drop", %{publication: p} do
    reports = pending(p, 10)
    assert :ok = run()
    assert_receive {:logged, _}

    # Count drops below the threshold: 9 young reports remain
    [first | _] = reports
    Reports.mark_forwarded(first.id)
    assert :ok = run()
    assert alerted_at() == nil

    pending(p, 1)
    assert :ok = run()
    assert_receive {:logged, _}
  end

  test "stays quiet while still above a threshold", %{publication: p} do
    pending(p, 1, 3_700)
    assert :ok = run()
    assert_receive {:logged, _}

    pending(p, 1)
    assert :ok = run()
    refute_receive {:logged, _}
    assert alerted_at()
  end

  test "sweep re-enqueues a report whose job is gone and does not duplicate one", %{
    publication: p
  } do
    [lost, live] = pending(p, 2)
    {:ok, _} = Oban.insert(ForwardReport.new(%{report_id: live.id}))

    assert :ok = run()
    assert_enqueued(worker: ForwardReport, args: %{report_id: lost.id})
    assert [_] = all_enqueued(worker: ForwardReport, args: %{report_id: live.id})

    assert :ok = run()
    assert [_] = all_enqueued(worker: ForwardReport, args: %{report_id: lost.id})
  end

  test "the sweep skips forwarded reports", %{publication: p} do
    done = report_fixture(user_fixture(), p, forwarded_at: DateTime.utc_now())
    assert :ok = run()
    refute_enqueued(worker: ForwardReport, args: %{report_id: done.id})
    assert Repo.get!(Report, done.id).forwarded_at
  end

  describe "log_channel_config/0" do
    setup do
      original = Application.fetch_env!(:fretmonk, Reports)
      on_exit(fn -> Application.put_env(:fretmonk, Reports, original) end)
      %{config: original}
    end

    test "logs when the Http channel has no URL", %{config: config} do
      Application.put_env(:fretmonk, Reports, Keyword.put(config, :channel_url, nil))

      log = capture_log([level: :error], fn -> assert :ok = Reports.log_channel_config() end)
      assert log =~ "report_channel_missing"
    end

    test "stays silent when configured or simulated", %{config: config} do
      log = capture_log([level: :error], fn -> Reports.log_channel_config() end)
      refute log =~ "report_channel_missing"

      Application.put_env(
        :fretmonk,
        Reports,
        Keyword.merge(config, channel: Fretmonk.Reports.Channel.Simulated, channel_url: nil)
      )

      log = capture_log([level: :error], fn -> Reports.log_channel_config() end)
      refute log =~ "report_channel_missing"
    end
  end
end
