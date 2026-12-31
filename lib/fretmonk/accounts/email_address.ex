defmodule Fretmonk.Accounts.EmailAddress do
  @moduledoc """
  The one rule for an email address typed to sign in (research.md R-09, spec FR-005).

  The address is trimmed and lower-cased, then accepted only when it is well formed and at most
  254 bytes. Nothing else is folded: no `+tag` removal, no dot removal. The same function serves
  the link request, the Google-account match and account deletion.
  """

  @max_bytes 254
  @label ~r/\A[a-z0-9-]+\z/

  @doc """
  Returns `{:ok, address}` with the normalized address, or `:error` when `value` is not an
  acceptable address (including a value that is not a binary).
  """
  @spec normalize(term()) :: {:ok, String.t()} | :error
  def normalize(value) when is_binary(value) do
    address = value |> String.trim() |> String.downcase()

    with true <- String.valid?(address),
         true <- byte_size(address) <= @max_bytes,
         [local, domain] <- String.split(address, "@"),
         true <- valid_local?(local),
         true <- valid_domain?(domain) do
      {:ok, address}
    else
      _ -> :error
    end
  end

  def normalize(_), do: :error

  defp valid_local?(local),
    do: local != "" and not String.match?(local, ~r/[[:space:][:cntrl:]]/u)

  defp valid_domain?(domain) do
    labels = String.split(domain, ".")

    length(labels) >= 2 and Enum.all?(labels, &String.match?(&1, @label))
  end
end
