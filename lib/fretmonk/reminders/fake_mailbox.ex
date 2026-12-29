defmodule Fretmonk.Reminders.FakeMailbox do
  @moduledoc """
  An in-memory Swoosh adapter for dev and the browser suite (research R-02, R-14): delivered
  emails are kept in a list a test can read, and two fault seams stand in for the sending
  service: a temporary failure that can be switched on and off, and a permanent rejection per
  address (the shape of a Postmark `406` answer, contracts/email.md § 4).

  Started under the application supervisor only when it is the configured mailer adapter.
  """
  use Swoosh.Adapter

  use Agent

  @initial %{emails: [], failing?: false, rejected: MapSet.new(), counter: 0}

  # The message ids carry a per-boot prefix: day rows outlive a restart in the e2e database, and a
  # message id must name one message there, as the real service's ids do.
  def start_link(_opts \\ []) do
    Agent.start_link(
      fn -> Map.put(@initial, :boot, Base.encode16(:crypto.strong_rand_bytes(4))) end,
      name: __MODULE__
    )
  end

  @doc "Whether the configured mailer adapter is this one, so the application starts it."
  def configured? do
    :fretmonk
    |> Application.get_env(Fretmonk.Reminders.Mailer, [])
    |> Keyword.get(:adapter) == __MODULE__
  end

  @impl Swoosh.Adapter
  def deliver(%Swoosh.Email{} = email, _config) do
    Agent.get_and_update(__MODULE__, fn state ->
      recipients = Enum.map(email.to, fn {_name, address} -> address end)

      cond do
        state.failing? ->
          {{:error, :temporarily_unavailable}, state}

        Enum.any?(recipients, &MapSet.member?(state.rejected, &1)) ->
          {{:error, {422, %{"ErrorCode" => 406, "Message" => "Inactive recipient"}}}, state}

        true ->
          id = "fake-message-#{state.boot}-#{state.counter + 1}"

          {{:ok, %{id: id}},
           %{state | counter: state.counter + 1, emails: [snapshot(email, id) | state.emails]}}
      end
    end)
  end

  @doc "The delivered emails, oldest first: `to, subject, text, html, headers, message_id`."
  def list, do: Agent.get(__MODULE__, &Enum.reverse(&1.emails))

  @doc "Forgets the delivered emails (the fault seams are left as they are)."
  def clear, do: Agent.update(__MODULE__, &%{&1 | emails: []})

  @doc "Every send returns a temporary error until `recover/0`."
  def fail, do: Agent.update(__MODULE__, &%{&1 | failing?: true})

  @doc "Sends succeed again."
  def recover, do: Agent.update(__MODULE__, &%{&1 | failing?: false})

  @doc "Sends to `address` answer with a permanent rejection."
  def reject(address) when is_binary(address),
    do: Agent.update(__MODULE__, &%{&1 | rejected: MapSet.put(&1.rejected, address)})

  @doc "Back to the initial state: no emails, no faults."
  def reset, do: Agent.update(__MODULE__, &Map.merge(@initial, %{boot: &1.boot}))

  defp snapshot(email, id) do
    %{
      to: Enum.map(email.to, fn {_name, address} -> address end),
      subject: email.subject,
      text: email.text_body,
      html: email.html_body,
      headers: email.headers,
      message_id: id
    }
  end
end
