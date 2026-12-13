defmodule Fretmonk.Reports.Channel.Http do
  @moduledoc """
  Posts a report as JSON to the configured HTTPS endpoint (contracts/team-channel.md).
  Only a 2xx answer counts as delivered; retries belong to the Oban worker.
  """
  @behaviour Fretmonk.Reports.Channel

  @receive_timeout 10_000

  @impl true
  def deliver(payload) do
    config = Application.get_env(:fretmonk, Fretmonk.Reports, [])

    case config[:channel_url] do
      url when is_binary(url) and url != "" -> post(url, config, payload)
      _ -> {:error, :not_configured}
    end
  end

  defp post(url, config, payload) do
    options =
      [
        url: url,
        json: payload,
        receive_timeout: @receive_timeout,
        retry: false,
        headers: auth_headers(config[:channel_token])
      ] ++ Keyword.get(config, :req_options, [])

    case Req.post(options) do
      {:ok, %Req.Response{status: status}} when status in 200..299 -> :ok
      {:ok, %Req.Response{status: status}} -> {:error, {:status, status}}
      {:error, exception} -> {:error, exception}
    end
  rescue
    exception -> {:error, exception}
  end

  defp auth_headers(token) when is_binary(token) and token != "",
    do: [authorization: "Bearer " <> token]

  defp auth_headers(_), do: []
end
