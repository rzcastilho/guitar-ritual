defmodule GuitarRitual.Exercises.YouTubeLink do
  @moduledoc """
  Recognises YouTube video links and extracts the video id (research.md R-04).

  Hosts are compared exactly after `URI.parse/1`, so look-alike hosts and userinfo
  tricks are refused. The typed link is never stored; only the id is.
  """

  @hosts ~w(youtube.com www.youtube.com m.youtube.com music.youtube.com
            youtube-nocookie.com www.youtube-nocookie.com youtu.be www.youtu.be)
  @id_format ~r/\A[A-Za-z0-9_-]{11}\z/

  @spec video_id(String.t() | nil) :: {:ok, String.t()} | {:error, :required | :not_recognized}
  def video_id(input) when is_binary(input) do
    case String.trim(input) do
      "" -> {:error, :required}
      trimmed -> trimmed |> with_scheme() |> parse()
    end
  end

  def video_id(_), do: {:error, :required}

  @doc "The watch URL of a valid stored id."
  @spec watch_url(String.t()) :: String.t()
  def watch_url(id) when is_binary(id), do: "https://www.youtube.com/watch?v=" <> id

  @doc "The link shown on a clip row (no scheme, no `www.`): `youtube.com/watch?v={id}`."
  @spec display_url(String.t()) :: String.t()
  def display_url(id) when is_binary(id), do: "youtube.com/watch?v=" <> id

  defp with_scheme(input) do
    if String.contains?(input, "://"), do: input, else: "https://" <> input
  end

  defp parse(input) do
    with %URI{scheme: scheme, host: host, userinfo: nil, port: port} = uri <-
           URI.parse(input),
         true <- is_binary(scheme) and String.downcase(scheme) in ["http", "https"],
         true <- port in [nil, 80, 443],
         true <- is_binary(host) and String.downcase(host) in @hosts,
         candidate when is_binary(candidate) <- candidate(String.downcase(host), uri),
         true <- Regex.match?(@id_format, candidate) do
      {:ok, candidate}
    else
      _ -> {:error, :not_recognized}
    end
  end

  defp candidate(host, uri) do
    segments = (uri.path || "") |> String.split("/", trim: true)

    cond do
      host in ["youtu.be", "www.youtu.be"] ->
        case segments do
          [id] -> id
          _ -> nil
        end

      true ->
        case segments do
          ["watch"] -> watch_param(uri.query)
          [kind, id] when kind in ["embed", "shorts", "live"] -> id
          _ -> nil
        end
    end
  end

  defp watch_param(nil), do: nil

  defp watch_param(query) do
    query |> URI.decode_query() |> Map.get("v")
  rescue
    ArgumentError -> nil
  end
end
