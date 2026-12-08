defmodule GuitarRitual.YouTubeTest do
  use ExUnit.Case, async: true

  alias GuitarRitual.YouTube

  @id "dQw4w9WgXcQ"

  defp stub(fun), do: Req.Test.stub(GuitarRitual.YouTube, fun)

  test "200 with a title is available" do
    stub(fn conn ->
      assert conn.params["url"] == "https://www.youtube.com/watch?v=#{@id}"
      Req.Test.json(conn, %{"title" => "A song"})
    end)

    assert YouTube.video_info(@id) == {:available, %{title: "A song"}}
  end

  test "the title is cut at 200 codepoints" do
    stub(&Req.Test.json(&1, %{"title" => String.duplicate("é", 300)}))
    assert {:available, %{title: title}} = YouTube.video_info(@id)
    assert String.length(title) == 200
  end

  test "200 without a title is unknown" do
    stub(&Req.Test.json(&1, %{"author" => "x"}))
    assert YouTube.video_info(@id) == :unknown
  end

  for status <- [400, 401, 403, 404] do
    test "#{status} is unavailable" do
      stub(&Plug.Conn.send_resp(&1, unquote(status), ""))
      assert YouTube.video_info(@id) == :unavailable
    end
  end

  for status <- [429, 500, 503] do
    test "#{status} is unknown" do
      stub(&Plug.Conn.send_resp(&1, unquote(status), ""))
      assert YouTube.video_info(@id) == :unknown
    end
  end

  test "a response slower than the lookup timeout is unknown" do
    stub(fn conn ->
      Process.sleep(1_000)
      Req.Test.json(conn, %{"title" => "late"})
    end)

    {microseconds, result} = :timer.tc(fn -> YouTube.video_info(@id) end)
    assert result == :unknown
    assert microseconds < 900_000
  end

  test "a transport error is unknown" do
    stub(&Req.Test.transport_error(&1, :econnrefused))
    assert YouTube.video_info(@id) == :unknown
  end

  test "a malformed body is unknown" do
    stub(&Plug.Conn.send_resp(&1, 200, "not json"))
    assert YouTube.video_info(@id) == :unknown
  end

  test "an invalid id never makes a request" do
    stub(fn _conn -> flunk("no request expected") end)
    assert YouTube.video_info("short") == :unknown
    assert YouTube.video_info("../../etc/passwd") == :unknown
    assert YouTube.video_info(nil) == :unknown
  end

  test "thumbnail_url/1 uses the configured base" do
    assert YouTube.thumbnail_url(@id) =~ ~r{/#{@id}/mqdefault\.jpg\z}
  end
end
