defmodule Fretmonk.Reports.Channel.Simulated do
  @moduledoc "Development channel: logs the forwarding and succeeds or fails per `simulate`."
  @behaviour Fretmonk.Reports.Channel

  require Logger

  @impl true
  def deliver(%{"report_id" => report_id}) do
    config = Application.get_env(:fretmonk, Fretmonk.Reports, [])

    case config[:simulate] do
      :fail ->
        {:error, :simulated}

      _ ->
        Logger.info("report_forwarded", event: "report_forwarded", report_id: report_id)
        :ok
    end
  end
end
