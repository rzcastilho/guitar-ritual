defmodule Mix.Tasks.Templates.Push do
  @shortdoc "Pushes a templates file to the team API"
  @moduledoc """
  Loads or updates templates through `PUT /team/templates`.

      FRETMONK_TEAM_TOKEN=grt_… mix templates.push [FILE] [--url URL]

  `FILE` defaults to `priv/content/templates.json` and `URL` to `http://localhost:4000`.
  Prints one line per key, or every error; exits non-zero on any non-200 answer.
  """
  use Mix.Task

  @default_file "priv/content/templates.json"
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
        String.trim_trailing(url, "/") <> "/team/templates",
        [
          json: body,
          auth: {:bearer, token},
          headers: [accept: "application/json"],
          retry: false
        ] ++ Application.get_env(:fretmonk, :team_push_req_options, [])
      )

    report(response)
  end

  defp report(%Req.Response{status: 200, body: %{"results" => results}}) do
    for %{"key" => key, "status" => status} <- results, do: Mix.shell().info("#{key}: #{status}")
  end

  defp report(%Req.Response{status: status, body: %{"errors" => errors}}) do
    for e <- errors do
      Mix.shell().error(
        "#{e["key"] || "item #{e["index"]}"} #{e["field"]} #{e["code"]}: #{e["message"]}"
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
