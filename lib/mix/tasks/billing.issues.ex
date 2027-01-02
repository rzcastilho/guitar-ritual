defmodule Mix.Tasks.Billing.Issues do
  @shortdoc "Lists payment issues for the team"
  @moduledoc """
  Lists payment issues (spec 070, FR-027): kind, time, account id, provider reference, amount and
  currency. Never card data and never an email address.

      mix billing.issues [--since YYYY-MM-DD] [--kind KIND]

  `KIND` is one of forged, unknown_account, mismatch, duplicate_paid, refund, chargeback.
  """
  use Mix.Task

  alias Fretmonk.Billing
  alias Fretmonk.Billing.PaymentIssue

  @impl Mix.Task
  def run(args) do
    {opts, _rest, invalid} =
      OptionParser.parse(args, strict: [since: :string, kind: :string])

    if invalid != [], do: Mix.raise("unknown option: #{inspect(invalid)}")

    Mix.Task.run("app.start")

    opts
    |> query_opts()
    |> Billing.list_issues()
    |> Enum.each(&Mix.shell().info(line(&1)))

    :ok
  end

  defp query_opts(opts) do
    Enum.flat_map(opts, fn
      {:since, value} ->
        case Date.from_iso8601(value) do
          {:ok, date} -> [since: date]
          {:error, _} -> Mix.raise("--since must be YYYY-MM-DD, got: #{value}")
        end

      {:kind, value} ->
        case Enum.find(PaymentIssue.kinds(), &(Atom.to_string(&1) == value)) do
          nil -> Mix.raise("--kind must be one of: #{Enum.join(PaymentIssue.kinds(), ", ")}")
          kind -> [kind: kind]
        end
    end)
  end

  defp line(issue) do
    Enum.join(
      [
        issue.kind,
        DateTime.to_iso8601(issue.inserted_at),
        issue.user_id || "-",
        issue.provider_ref || "-",
        issue.amount || "-",
        issue.currency || "-"
      ],
      "\t"
    )
  end
end
