defmodule Fretmonk.Reports.ForwardReportTest do
  use Fretmonk.DataCase, async: true
  use Oban.Testing, repo: Fretmonk.Repo

  import Fretmonk.ReportsFixtures

  alias Fretmonk.Reports.Report
  alias Fretmonk.Reports.Workers.ForwardReport

  @url "https://channel.test/reports"

  setup do
    original = Application.fetch_env!(:fretmonk, Fretmonk.Reports)
    on_exit(fn -> Application.put_env(:fretmonk, Fretmonk.Reports, original) end)

    publication = reportable_publication_fixture()
    report = report_fixture(Fretmonk.AccountsFixtures.user_fixture(), publication)
    %{report: report, publication: publication, config: original}
  end

  defp put_config(config, overrides),
    do: Application.put_env(:fretmonk, Fretmonk.Reports, Keyword.merge(config, overrides))

  defp stub_ok(test_pid) do
    Req.Test.stub(Fretmonk.Reports.Channel, fn conn ->
      {:ok, body, conn} = Plug.Conn.read_body(conn)
      send(test_pid, {:request, conn, Jason.decode!(body)})
      Req.Test.json(conn, %{})
    end)
  end

  defp forwarded_at(report), do: Repo.get!(Report, report.id).forwarded_at

  test "posts the contract payload and records the delivery", %{
    report: report,
    publication: publication
  } do
    stub_ok(self())

    assert :ok = perform_job(ForwardReport, %{report_id: report.id})
    assert_receive {:request, conn, body}

    assert conn.method == "POST"
    assert Plug.Conn.get_req_header(conn, "authorization") == []
    assert body == payload_fixture(report, publication)
    assert %DateTime{} = forwarded_at(report)
    refute inspect(body) =~ "@"
  end

  test "sends the bearer header only when a token is set", %{report: report, config: config} do
    put_config(config, channel_token: "s3cret")
    stub_ok(self())

    assert :ok = perform_job(ForwardReport, %{report_id: report.id})
    assert_receive {:request, conn, _body}
    assert Plug.Conn.get_req_header(conn, "authorization") == ["Bearer s3cret"]
  end

  test "a non-2xx answer leaves the report pending", %{report: report} do
    Req.Test.stub(Fretmonk.Reports.Channel, &Plug.Conn.send_resp(&1, 500, "boom"))

    assert {:error, {:status, 500}} = perform_job(ForwardReport, %{report_id: report.id})
    assert forwarded_at(report) == nil
  end

  test "a timeout leaves the report pending", %{report: report} do
    Req.Test.stub(Fretmonk.Reports.Channel, &Req.Test.transport_error(&1, :timeout))

    assert {:error, _} = perform_job(ForwardReport, %{report_id: report.id})
    assert forwarded_at(report) == nil
  end

  test "no channel URL leaves the report pending", %{report: report, config: config} do
    put_config(config, channel_url: nil)

    assert {:error, :not_configured} = perform_job(ForwardReport, %{report_id: report.id})
    assert forwarded_at(report) == nil
  end

  test "a forwarded report is never sent again", %{report: report} do
    stub_ok(self())
    assert :ok = perform_job(ForwardReport, %{report_id: report.id})
    assert_receive {:request, _conn, _body}
    first = forwarded_at(report)

    assert :ok = perform_job(ForwardReport, %{report_id: report.id})
    refute_receive {:request, _conn, _body}
    assert forwarded_at(report) == first
  end

  test "a missing report is dropped" do
    assert :ok = perform_job(ForwardReport, %{report_id: Ecto.UUID.generate()})
  end

  test "a detached reporter goes out as a deleted account", %{
    report: report,
    publication: publication
  } do
    Repo.update_all(from(r in Report, where: r.id == ^report.id),
      set: [reporter_id: nil, reporter_name: nil]
    )

    stub_ok(self())
    assert :ok = perform_job(ForwardReport, %{report_id: report.id})
    assert_receive {:request, _conn, body}

    assert body["reporter"] == %{"id" => nil, "name" => "deleted account"}
    assert body["author"]["id"] == publication.user_id
  end

  test "a report without a comment says none", %{publication: publication} do
    report = report_fixture(Fretmonk.AccountsFixtures.user_fixture(), publication, comment: nil)
    stub_ok(self())

    assert :ok = perform_job(ForwardReport, %{report_id: report.id})
    assert_receive {:request, _conn, body}
    assert body["comment"] == %{"content_type" => "text/plain", "text" => "none"}
  end

  test "markup in the comment stays plain JSON text", %{publication: publication} do
    comment = ~s|<script>alert("x")</script> & <b>bold</b>|

    report =
      report_fixture(Fretmonk.AccountsFixtures.user_fixture(), publication, comment: comment)

    stub_ok(self())

    assert :ok = perform_job(ForwardReport, %{report_id: report.id})
    assert_receive {:request, _conn, body}
    assert body["comment"]["text"] == comment
    assert body["comment"]["content_type"] == "text/plain"
  end

  test "backoff grows and is capped at 600 seconds" do
    backoff = &ForwardReport.backoff(%Oban.Job{attempt: &1})

    assert backoff.(1) in 2..3
    assert backoff.(5) in 32..36
    for attempt <- [10, 11, 50, 5_000], do: assert(backoff.(attempt) in 600..660)
    assert @url =~ "https"
  end
end
