defmodule GuitarRitual.TeamContent do
  @moduledoc """
  The team's one write operation for templates and ready-made plans (research R-04).

  Templates are validated first, then plans against the template keys visible after the
  request's own templates are applied. Only when nothing is invalid does one transaction apply
  the templates and then the plans, so a request is all or nothing across both sections.
  """
  alias GuitarRitual.{Gallery, Repo, Templates}
  alias GuitarRitual.Gallery.PlanInput
  alias GuitarRitual.Templates.{Input, TeamIdentity}

  @repo_opts [log: false]
  @top_level_fields ~w(templates plans)

  @type result :: %{key: String.t(), status: :loaded | :updated | :unchanged}
  @type section_error :: %{
          required(:section) => String.t(),
          required(:key) => String.t() | nil,
          required(:field) => String.t(),
          required(:code) => String.t(),
          required(:message) => String.t(),
          optional(:index) => non_neg_integer()
        }

  @doc """
  Loads or updates templates and plans, all or nothing. Errors carry `:section`
  (`"request"`, `"templates"` or `"plans"`).
  """
  @spec apply(TeamIdentity.t(), map()) ::
          {:ok, %{templates: [result()], plans: [result()]}} | {:error, [section_error()]}
  def apply(%TeamIdentity{} = identity, params) do
    with {:ok, template_params, plan_params} <- split(params),
         {:ok, templates, plans} <- validate(template_params, plan_params) do
      run(identity, templates, plans, 2)
    end
  end

  @doc """
  The 009 behavior of `PUT /team/templates` (no plans): validated, all or nothing, one retry
  when a concurrent first load of the same key wins.
  """
  @spec apply_templates(TeamIdentity.t(), map()) :: {:ok, [result()]} | {:error, [Input.error()]}
  def apply_templates(%TeamIdentity{} = identity, params) do
    with {:ok, items} <- Input.validate_batch(params) do
      {:ok, run_templates(identity, items, 2)}
    end
  end

  defp run_templates(identity, items, attempts_left) do
    case Repo.transaction(fn -> Templates.apply_items(identity, items) end, @repo_opts) do
      {:ok, results} ->
        results

      {:error, :conflict} when attempts_left > 1 ->
        run_templates(identity, items, attempts_left - 1)

      {:error, reason} ->
        raise "template batch failed: #{inspect(reason)}"
    end
  end

  defp split(params) when is_map(params) do
    unknown =
      params
      |> Map.keys()
      |> Enum.map(&to_string/1)
      |> Enum.reject(&(&1 in @top_level_fields))
      |> Enum.sort()
      |> Enum.map(&request_error(&1, "field_unknown", "unknown field"))

    templates = fetch(params, "templates")
    plans = fetch(params, "plans")

    cond do
      unknown != [] -> {:error, unknown}
      empty?(templates) and empty?(plans) -> {:error, [content_required()]}
      true -> {:ok, templates, plans}
    end
  end

  defp split(_), do: {:error, [content_required()]}

  defp content_required do
    request_error("templates", "content_required", "send a non-empty list of templates or plans")
  end

  defp request_error(field, code, message),
    do: %{section: "request", key: nil, field: field, code: code, message: message}

  # A section that is absent or an empty list is "not sent"; anything else is validated.
  defp empty?(value), do: value in [nil, []]

  defp validate(template_params, plan_params) do
    {templates, template_errors} =
      if empty?(template_params),
        do: {[], []},
        else: tag(Input.validate_batch(%{"templates" => template_params}), "templates")

    {plans, plan_errors} =
      if empty?(plan_params),
        do: {[], []},
        else: tag(validate_plans(plan_params, templates), "plans")

    case template_errors ++ plan_errors do
      [] -> {:ok, templates, plans}
      errors -> {:error, errors}
    end
  end

  defp validate_plans(plan_params, templates) do
    PlanInput.validate_batch(
      %{"plans" => plan_params},
      visible_template_keys(plan_params, templates)
    )
  end

  # Keys a block may reference: listed templates already stored, plus templates of this request
  # that carry a Portuguese name (they are applied first, in the same transaction).
  defp visible_template_keys(plan_params, templates) do
    sent =
      for template <- templates,
          template && Map.has_key?(template.texts, "pt"),
          into: MapSet.new() do
        template.key
      end

    referenced =
      if is_list(plan_params) do
        for plan <- plan_params,
            is_map(plan),
            blocks = fetch(plan, "blocks"),
            is_list(blocks),
            block <- blocks,
            is_map(block),
            key = fetch(block, "template"),
            is_binary(key),
            do: key
      else
        []
      end

    MapSet.union(sent, Templates.visible_keys(Enum.uniq(referenced)))
  end

  defp tag({:ok, items}, _section), do: {items, []}

  defp tag({:error, errors}, section) do
    {[], Enum.map(errors, &Map.put(&1, :section, section))}
  end

  defp run(identity, templates, plans, attempts_left) do
    transaction = fn ->
      %{
        templates: Templates.apply_items(identity, templates),
        plans: Gallery.apply_items(identity, plans)
      }
    end

    case Repo.transaction(transaction, @repo_opts) do
      {:ok, results} ->
        {:ok, results}

      {:error, :conflict} when attempts_left > 1 ->
        run(identity, templates, plans, attempts_left - 1)

      {:error, {:template_unknown, plan_key, block_index}} ->
        {:error,
         [
           %{
             section: "plans",
             key: plan_key,
             field: "blocks[#{block_index}].template",
             code: "template_unknown",
             message: "template does not exist or has no pt name"
           }
         ]}

      {:error, reason} ->
        raise "team content request failed: #{inspect(reason)}"
    end
  end

  defp fetch(map, key) when is_map(map) do
    Enum.find_value(map, fn {k, value} -> if to_string(k) == key, do: {value} end)
    |> case do
      {value} -> value
      nil -> nil
    end
  end
end
