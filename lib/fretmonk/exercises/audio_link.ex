defmodule Fretmonk.Exercises.AudioLink do
  @moduledoc """
  The "complete, secure link" grammar of an audio item (research.md R-02).

  A link is valid when it is a well-formed `https` URL with a plain ASCII host and no
  user information. Non-ASCII characters are allowed only after the host.
  """

  @max_length 2048
  @host_format ~r/\A[A-Za-z0-9.-]+\z/

  @doc "Validates and trims a typed link."
  @spec validate(term()) :: {:ok, String.t()} | {:error, :required | :invalid | :too_long}
  def validate(input) when is_binary(input) do
    trimmed = String.trim(input)

    cond do
      trimmed == "" -> {:error, :required}
      String.length(trimmed) > @max_length -> {:error, :too_long}
      Regex.match?(~r/\s/u, trimmed) -> {:error, :invalid}
      secure?(trimmed) -> {:ok, trimmed}
      true -> {:error, :invalid}
    end
  end

  def validate(_input), do: {:error, :required}

  @doc "The display source: lowercased host without port and without one leading `www.`."
  @spec domain(String.t()) :: String.t()
  def domain(url) when is_binary(url) do
    case URI.new(encode_non_ascii(url)) do
      {:ok, %URI{host: host}} when is_binary(host) ->
        host |> String.downcase() |> String.replace_prefix("www.", "")

      _ ->
        ""
    end
  end

  defp secure?(url) do
    case URI.new(encode_non_ascii(url)) do
      {:ok, %URI{scheme: scheme, host: host, userinfo: nil}}
      when is_binary(scheme) and is_binary(host) ->
        String.downcase(scheme) == "https" and Regex.match?(@host_format, host)

      _ ->
        false
    end
  end

  defp encode_non_ascii(url) do
    for <<char::utf8 <- url>>, into: "" do
      if char > 127, do: URI.encode(<<char::utf8>>, fn _ -> false end), else: <<char>>
    end
  end
end
