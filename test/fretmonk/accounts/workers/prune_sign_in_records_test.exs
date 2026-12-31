defmodule Fretmonk.Accounts.Workers.PruneSignInRecordsTest do
  use Fretmonk.DataCase, async: false
  use Oban.Testing, repo: Fretmonk.Repo

  import ExUnit.CaptureLog

  alias Fretmonk.Accounts.{EmailSignIn, EmailSignInLink, EmailSignInRequest}
  alias Fretmonk.Accounts.Workers.PruneSignInRecords
  alias Fretmonk.Clock

  @device :crypto.hash(:sha256, "device-nonce")

  defp request(address) do
    {:ok, :queued} =
      EmailSignIn.request_link(address,
        return_to: nil,
        locale: "en-US",
        place: "127.0.0.1",
        device_hash: @device
      )
  end

  defp ago(seconds), do: DateTime.add(Clock.utc_now(), -seconds, :second)

  test "removes request rows older than an hour and links past expires_at, keeps younger ones" do
    request("old@example.com")
    request("young@example.com")

    old_link = Repo.get_by!(EmailSignInLink, email: "old@example.com")
    young_link = Repo.get_by!(EmailSignInLink, email: "young@example.com")

    Repo.update_all(from(l in EmailSignInLink, where: l.id == ^old_link.id),
      set: [expires_at: ago(1)]
    )

    # The first two request rows belong to "old@example.com", the next two to "young@example.com".
    [first, second | younger] = Repo.all(from r in EmailSignInRequest, order_by: r.id)

    Repo.update_all(from(r in EmailSignInRequest, where: r.id in ^[first.id, second.id]),
      set: [inserted_at: ago(3601)]
    )

    assert :ok = perform_job(PruneSignInRecords, %{})

    assert [%{id: id}] = Repo.all(EmailSignInLink)
    assert id == young_link.id

    assert Repo.all(from r in EmailSignInRequest, order_by: r.id, select: r.id) ==
             Enum.map(younger, & &1.id)
  end

  test "keeps a request row just inside the hour and a link just before its expiry" do
    request("ana@example.com")
    Repo.update_all(EmailSignInRequest, set: [inserted_at: ago(3599)])
    Repo.update_all(EmailSignInLink, set: [expires_at: DateTime.add(Clock.utc_now(), 5, :second)])

    assert :ok = perform_job(PruneSignInRecords, %{})

    assert Repo.aggregate(EmailSignInLink, :count) == 1
    assert Repo.aggregate(EmailSignInRequest, :count) == 2
  end

  test "EmailSignIn.prune/1 returns {links, requests}" do
    request("ana@example.com")
    Repo.update_all(EmailSignInRequest, set: [inserted_at: ago(7200)])
    Repo.update_all(EmailSignInLink, set: [expires_at: ago(10)])

    assert {1, 2} = EmailSignIn.prune(Clock.utc_now())
  end

  test "logs only the counts" do
    request("ana@example.com")
    Repo.update_all(EmailSignInRequest, set: [inserted_at: ago(7200)])

    previous = Logger.level()
    Logger.configure(level: :info)
    on_exit(fn -> Logger.configure(level: previous) end)

    log = capture_log(fn -> assert :ok = perform_job(PruneSignInRecords, %{}) end)

    assert log =~ "event=sign_in_prune links=0 requests=2"
    refute log =~ "ana@example.com"
  end

  # The test config keeps Oban's plugins down to the pruner (Oban refuses to start with a crontab
  # worker it cannot load in `testing: :manual`), so the crontab is read from the base config file.
  test "the cron entry exists in the Oban config, on the default queue" do
    {config, _imports} = Config.Reader.read_imports!("config/config.exs", env: :dev)

    crontab =
      for {Oban.Plugins.Cron, options} <- config[:fretmonk][Oban][:plugins],
          entry <- options[:crontab],
          do: entry

    assert {"*/15 * * * *", PruneSignInRecords} in crontab
    assert PruneSignInRecords.__opts__()[:queue] == :default
  end
end
