defmodule Mix.Tasks.Content.Push do
  @shortdoc "Pushes templates and ready-made plans to the team API"
  @moduledoc """
  Loads or updates templates and ready-made plans through `PUT /team/content`.

      FRETMONK_TEAM_TOKEN=grt_… mix content.push [FILE] [--url URL]

  `FILE` defaults to `priv/content/plans.json` and `URL` to `http://localhost:4000`. Prints one
  line per key (`templates <key>: <status>`, `plans <key>: <status>`), or every error as
  `<section> <key|item N> <field> <code>: <message>`; exits non-zero on any non-200 answer.
  """
  use Mix.Task

  @default_file "priv/content/plans.json"
  @default_url "http://localhost:4000"

  @impl Mix.Task
  def run(args) do
    {opts, rest} = OptionParser.parse!(args, strict: [url: :string])
    file = List.first(rest) || @default_file
    url = Keyword.get(opts, :url, @default_url)

    token =
      System.get_env("FRETMONK_TEAM_TOKEN") || Mix.raise("set FRETMONK_TEAM_TOKEN")

    body = file |> File.read!() |> Jason.decode!()
    Application.ensure_all_started(:req)

    response =
      Req.put!(
        String.trim_trailing(url, "/") <> "/team/content",
        [
          json: body,
          auth: {:bearer, token},
          headers: [accept: "application/json"],
          retry: false
        ] ++ Application.get_env(:fretmonk, :team_push_req_options, [])
      )

    report(response)
  end

  defp report(%Req.Response{status: 200, body: %{"templates" => templates, "plans" => plans}}) do
    for {section, results} <- [{"templates", templates}, {"plans", plans}],
        %{"key" => key, "status" => status} <- results do
      Mix.shell().info("#{section} #{key}: #{status}")
    end

    :ok
  end

  defp report(%Req.Response{status: status, body: %{"errors" => errors}}) do
    for e <- errors do
      Mix.shell().error(
        "#{e["section"]} #{e["key"] || "item #{e["index"]}"} #{e["field"]} #{e["code"]}: #{e["message"]}"
      )
    end

    Mix.raise("push failed (HTTP #{status})")
  end

  defp report(%Req.Response{status: status, body: %{"message" => message}}) do
    Mix.shell().error(message)
    Mix.raise("push failed (HTTP #{status})")
  end

  defp report(%Req.Response{status: status}), do: Mix.raise("push failed (HTTP #{status})")
end
