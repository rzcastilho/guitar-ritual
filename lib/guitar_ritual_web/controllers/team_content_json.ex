defmodule GuitarRitualWeb.TeamContentJSON do
  @moduledoc "JSON bodies of the team content API (contracts/team-api.md)."

  def update(%{results: %{templates: templates, plans: plans}}) do
    %{templates: Enum.map(templates, &result/1), plans: Enum.map(plans, &result/1)}
  end

  def errors(%{errors: errors}), do: %{errors: Enum.map(errors, &error/1)}

  def changes(%{changes: changes}) do
    %{
      changes:
        Enum.map(changes, fn change ->
          %{
            identity: change.identity_label,
            action: change.action,
            key: change.plan_key,
            at: DateTime.to_iso8601(change.inserted_at)
          }
        end)
    }
  end

  def key_invalid(_assigns) do
    %{
      errors: [
        %{
          key: nil,
          field: "key",
          code: "key_invalid",
          message: "must be 1–64 characters of a–z, 0–9 and -, starting with a letter or digit"
        }
      ]
    }
  end

  defp result(%{key: key, status: status}), do: %{key: key, status: status}

  # Items whose key is itself invalid carry `key: null` and their position instead.
  defp error(%{key: nil} = error),
    do: Map.take(error, [:section, :key, :index, :field, :code, :message])

  defp error(error), do: Map.take(error, [:section, :key, :field, :code, :message])
end
