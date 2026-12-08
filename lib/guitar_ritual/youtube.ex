defmodule GuitarRitual.YouTube do
  @moduledoc """
  Display-only lookup of a video's availability and title through YouTube's public
  oEmbed endpoint (contracts/youtube-lookup.md).

  Nothing here is stored, nothing blocks add or save, and nothing logs the video id,
  link or title; only the outcome category is logged at `:debug`.
  """
  require Logger

  @id_format ~r/\A[A-Za-z0-9_-]{11}\z/
  @max_title 200
  @unavailable_statuses [400, 401, 403, 404]

  @type info :: {:available, %{title: String.t()}} | :unavailable | :unknown

  @doc "Looks up `video_id`; any problem degrades to `:unknown`."
  @spec video_info(String.t()) :: info()
  def video_info(video_id) when is_binary(video_id) do
    if Regex.match?(@id_format, video_id), do: lookup(video_id), else: :unknown
  end

  def video_info(_), do: :unknown

  @doc "The thumbnail URL of a video."
  @spec thumbnail_url(String.t()) :: String.t()
  def thumbnail_url(video_id), do: "#{config(:thumbnail_base)}/#{video_id}/mqdefault.jpg"

  defp lookup(video_id) do
    timeout = config(:lookup_timeout)
    task = Task.async(fn -> request(video_id, timeout) end)

    case Task.yield(task, timeout) || Task.shutdown(task, :brutal_kill) do
      {:ok, result} ->
        result

      _ ->
        log(:timeout)
        :unknown
    end
  end

  defp request(video_id, timeout) do
    {connect_options, extra_options} = Keyword.pop(config(:req_options), :connect_options, [])

    options =
      [
        url: config(:oembed_url),
        params: [format: "json", url: "https://www.youtube.com/watch?v=" <> video_id],
        headers: [accept: "application/json"],
        retry: false,
        receive_timeout: timeout,
        connect_options: Keyword.merge([timeout: timeout], connect_options)
      ] ++ extra_options

    case Req.get(options) do
      {:ok, %Req.Response{status: 200, body: %{"title" => title}}} when is_binary(title) ->
        log(:available)
        {:available, %{title: String.slice(title, 0, @max_title)}}

      {:ok, %Req.Response{status: 200}} ->
        log(:status)
        :unknown

      {:ok, %Req.Response{status: status}} when status in @unavailable_statuses ->
        log(:unavailable)
        :unavailable

      {:ok, %Req.Response{}} ->
        log(:status)
        :unknown

      {:error, _} ->
        log(:transport)
        :unknown
    end
  rescue
    _ ->
      log(:transport)
      :unknown
  end

  defp log(outcome), do: Logger.debug("youtube lookup", event: "youtube.lookup", outcome: outcome)

  defp config(key) do
    :guitar_ritual
    |> Application.get_env(:youtube, [])
    |> Keyword.fetch!(key)
  end
end
