defmodule Fretmonk.Languages do
  @moduledoc """
  Supported interface languages (FR-001 to FR-005).

  The list comes from `config :fretmonk, :languages`. The first entry is the source
  language and the runtime fallback; `:default_language` is used when the browser
  lists no supported language.
  """

  @max_header_bytes 1024
  @max_entries 20

  @type language :: %{
          code: String.t(),
          gettext: String.t(),
          content: String.t(),
          native_name: String.t()
        }

  @doc "All configured languages, source language first."
  @spec all() :: [language()]
  def all, do: Application.fetch_env!(:fretmonk, :languages)

  @doc "Codes of all configured languages."
  @spec codes() :: [String.t()]
  def codes, do: Enum.map(all(), & &1.code)

  @doc "Whether `code` is a configured language code."
  @spec supported?(term()) :: boolean()
  def supported?(code) when is_binary(code), do: code in codes()
  def supported?(_), do: false

  @doc "The language entry for `code`; raises when unsupported."
  @spec fetch!(String.t()) :: language()
  def fetch!(code) do
    Enum.find(all(), &(&1.code == code)) ||
      raise ArgumentError, "unsupported language: #{inspect(code)}"
  end

  @doc "The source language entry (first configured)."
  @spec source() :: language()
  def source, do: hd(all())

  @doc "The code used when the browser lists no supported language."
  @spec default() :: String.t()
  def default, do: Application.fetch_env!(:fretmonk, :default_language)

  @doc "Gettext locale name for a language code."
  @spec gettext_locale(String.t()) :: String.t()
  def gettext_locale(code), do: fetch!(code).gettext

  @doc "Content language (exercise/library content) for a language code."
  @spec content(String.t()) :: String.t()
  def content(code), do: fetch!(code).content

  @doc """
  Picks a supported language code from a raw `accept-language` header.

  Entries are ordered by weight (stable); `q=0` and `*` are dropped, invalid weights
  count as 0. Matching is by primary subtag, case-insensitive. Falls back to `default/0`.
  """
  @spec from_accept_language(String.t() | nil) :: String.t()
  def from_accept_language(header) when is_binary(header) do
    header
    |> binary_part(0, min(byte_size(header), @max_header_bytes))
    |> String.split(",")
    |> Enum.take(@max_entries)
    |> Enum.map(&parse_entry/1)
    |> Enum.reject(fn {tag, q} -> tag == "" or tag == "*" or q <= 0 end)
    |> Enum.sort_by(fn {_tag, q} -> q end, :desc)
    |> Enum.find_value(default(), fn {tag, _q} -> match(tag) end)
  end

  def from_accept_language(_), do: default()

  defp parse_entry(entry) do
    [tag | params] = entry |> String.split(";") |> Enum.map(&String.trim/1)
    {String.downcase(tag), weight(params)}
  end

  defp weight(params) do
    Enum.find_value(params, 1.0, fn param ->
      case String.split(param, "=", parts: 2) do
        [key, value] ->
          if String.downcase(String.trim(key)) == "q", do: parse_weight(String.trim(value))

        _ ->
          nil
      end
    end)
  end

  defp parse_weight(value) do
    case Float.parse(value) do
      {q, ""} when q >= 0 and q <= 1 -> q
      _ -> 0.0
    end
  end

  defp match(tag) do
    primary = primary_subtag(tag)

    Enum.find_value(all(), fn %{code: code} ->
      if primary_subtag(code) == primary, do: code
    end)
  end

  defp primary_subtag(tag) do
    tag |> String.downcase() |> String.split("-", parts: 2) |> hd()
  end
end
