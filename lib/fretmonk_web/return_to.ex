defmodule FretmonkWeb.ReturnTo do
  @moduledoc """
  Validation of the post-sign-in destination (R-09, FR-008).

  Only an internal path (with its query) is accepted, so the value can never
  turn the sign-in flow into an open redirect.
  """

  @max_bytes 2048

  @doc """
  Returns `value` as a safe internal path + query, or `nil` when it is not one.

  The fragment is dropped. The sign-in screen and its sub-pages (`/sign-in/...`), sign-out, the
  display name step (`/account/name`) and the auth and simulator endpoints are never valid
  destinations.
  """
  @spec sanitize(term()) :: String.t() | nil
  def sanitize(value) when is_binary(value) and byte_size(value) <= @max_bytes do
    with false <- unsafe_chars?(value),
         {:ok, %URI{scheme: nil, host: nil, userinfo: nil, port: nil, path: path} = uri} <-
           URI.new(value),
         true <- safe_path?(path) do
      if uri.query, do: path <> "?" <> uri.query, else: path
    else
      _ -> nil
    end
  end

  def sanitize(_), do: nil

  defp safe_path?("/" <> _ = path) do
    decoded = URI.decode(path)

    not (unsafe_chars?(decoded) or
           String.starts_with?(decoded, "//") or
           String.contains?(decoded, "\\") or
           excluded?(path) or excluded?(decoded))
  rescue
    ArgumentError -> false
  end

  defp safe_path?(_), do: false

  defp unsafe_chars?(string), do: String.match?(string, ~r/[\x00-\x20\x7f\\]/u)

  defp excluded?(path) do
    path = String.trim_trailing(path, "/")

    path in ["", "/sign-in", "/sign-out", "/auth", "/account/name"] or
      String.starts_with?(path, ["/sign-in/", "/auth/", "/__simulated_google/", "/__test__/"])
  end
end
