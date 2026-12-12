defmodule Mix.Tasks.ContentPushTest do
  use ExUnit.Case, async: false

  alias Mix.Tasks.Content.Push

  setup do
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)
    Req.Test.set_req_test_to_shared(%{})
    System.put_env("FRETMONK_TEAM_TOKEN", "grt_test")
    on_exit(fn -> System.delete_env("FRETMONK_TEAM_TOKEN") end)

    file = Path.join(System.tmp_dir!(), "content-push-#{System.unique_integer([:positive])}.json")

    body = %{
      "templates" => [%{"key" => "a-1", "clips" => [%{"url" => "https://youtu.be/dQw4w9WgXcQ"}]}]
    }

    File.write!(file, Jason.encode!(body))
    on_exit(fn -> File.rm(file) end)
    %{push_file: file, body: body}
  end

  defp stub(status, response) do
    test = self()

    Req.Test.stub(Fretmonk.TeamPush, fn conn ->
      {:ok, raw, conn} = Plug.Conn.read_body(conn)
      send(test, {:request, conn.request_path, Plug.Conn.get_req_header(conn, "accept"), raw})

      conn
      |> Plug.Conn.put_status(status)
      |> Req.Test.json(response)
    end)
  end

  test "sends the body unchanged with accept json; 413 prints the message and fails", ctx do
    message = "request body exceeds 1,000,000 bytes; split the file into smaller requests"
    stub(413, %{"error" => "body_too_large", "limit_bytes" => 1_000_000, "message" => message})

    assert_raise Mix.Error, ~r/HTTP 413/, fn -> Push.run([ctx.push_file]) end

    assert_received {:request, "/team/content", ["application/json"], raw}
    assert Jason.decode!(raw) == ctx.body
    assert_received {:mix_shell, :error, [^message]}
  end

  test "422 output is unchanged and fails", ctx do
    errors = [
      %{
        "section" => "templates",
        "key" => "a-1",
        "field" => "tuning",
        "code" => "tuning_invalid",
        "message" => "bad"
      }
    ]

    stub(422, %{"errors" => errors})

    assert_raise Mix.Error, ~r/HTTP 422/, fn -> Push.run([ctx.push_file]) end
    assert_received {:mix_shell, :error, [line]}
    assert line =~ "tuning tuning_invalid: bad"
  end

  test "200 output is unchanged", ctx do
    stub(200, %{"templates" => [%{"key" => "a-1", "status" => "loaded"}], "plans" => []})

    Push.run([ctx.push_file])
    assert_received {:mix_shell, :info, ["templates a-1: loaded"]}
  end
end
