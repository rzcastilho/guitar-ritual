defmodule Fretmonk.Billing.Purchase do
  @moduledoc """
  One attempt to buy Pro, by card or by Pix (data-model.md § 2).

  Only `plan`, `method`, `currency` and `pix_reminder_opt_in` come from the buyer's choice.
  `user_id`, `amount`, `age_confirmed_at`, `provider` and every provider reference are set
  programmatically and never cast. The Pix code and its QR address are cleared on every
  terminal state (R-14).
  """
  use Ecto.Schema

  import Ecto.Changeset

  alias Fretmonk.Accounts.User

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @plans [:monthly, :yearly]
  @methods [:card, :pix]
  @currencies [:usd, :brl]
  @states [:started, :awaiting_payment, :paid, :refused, :cancelled, :expired, :voided]
  @providers ["stripe", "simulated"]
  @terminal [:paid, :refused, :cancelled, :expired, :voided]

  # A `started` purchase that fails at the company is deleted, never moved (FR-021). A payment that
  # still arrives for an expired, voided or cancelled purchase is honored.
  @transitions %{
    started: [:awaiting_payment],
    awaiting_payment: [:paid, :refused, :cancelled, :expired, :voided],
    expired: [:paid],
    voided: [:paid],
    cancelled: [:paid],
    refused: [],
    paid: []
  }

  @type t :: %__MODULE__{}

  schema "purchases" do
    belongs_to :user, User
    field :plan, Ecto.Enum, values: @plans
    field :method, Ecto.Enum, values: @methods
    field :currency, Ecto.Enum, values: @currencies
    field :amount, :integer
    field :state, Ecto.Enum, values: @states, default: :started
    field :age_confirmed_at, :utc_datetime
    field :starts_at, :utc_datetime
    field :provider, :string
    field :provider_session_ref, :string
    field :provider_payment_ref, :string
    field :provider_subscription_ref, :string
    field :pix_code, :string
    field :pix_qr_url, :string
    field :expires_at, :utc_datetime
    field :pix_reminder_opt_in, :boolean, default: false

    timestamps(type: :utc_datetime)
  end

  @doc "The states, in the order of data-model.md § 2."
  def states, do: @states

  @doc "The states that hold no code, payment or Pro by themselves."
  def terminal_states, do: @terminal

  @doc "Whether a purchase may move from state `from` to `to`."
  @spec transition?(atom(), atom()) :: boolean()
  def transition?(from, to), do: to in Map.get(@transitions, from, [])

  @doc """
  The first changeset of a purchase. The struct carries `user_id`, `amount`, `age_confirmed_at`,
  `provider` and `starts_at`; only the buyer's choice is cast. `pix_reminder_opt_in` is forced
  `false` for card.
  """
  @spec create_changeset(t(), map()) :: Ecto.Changeset.t()
  def create_changeset(%__MODULE__{} = purchase, attrs) do
    purchase
    |> cast(attrs, [:plan, :method, :currency, :pix_reminder_opt_in])
    |> validate_required([:plan, :method, :currency])
    |> validate_pix_only_brl()
    |> validate_amount()
    |> validate_required_field(:age_confirmed_at)
    |> validate_required_field(:user_id)
    |> validate_inclusion(:provider, @providers)
    |> clear_reminder_opt_in_for_card()
    |> check_constraint(:method, name: :purchases_pix_brl_check)
    |> check_constraint(:amount, name: :purchases_amount_check)
  end

  @doc """
  The company's answer to the start of a purchase, set programmatically: the session and payment
  references, the Pix code and QR address (HTTPS only) and the expiry. Moves `started` to
  `awaiting_payment`.
  """
  @spec provider_changeset(t(), map()) :: Ecto.Changeset.t()
  def provider_changeset(%__MODULE__{} = purchase, attrs) when is_map(attrs) do
    purchase
    |> change(
      Map.take(attrs, [
        :provider_session_ref,
        :provider_payment_ref,
        :pix_code,
        :pix_qr_url,
        :expires_at
      ])
    )
    |> validate_https(:pix_qr_url)
    |> transition_to(:awaiting_payment)
    |> unique_constraint(:provider_payment_ref, name: :purchases_provider_payment_ref_index)
  end

  @doc "Sets the subscription reference of `checkout.session.completed`, programmatically."
  @spec subscription_ref_changeset(t(), String.t()) :: Ecto.Changeset.t()
  def subscription_ref_changeset(%__MODULE__{} = purchase, ref) when is_binary(ref),
    do: change(purchase, provider_subscription_ref: ref)

  @doc """
  Moves the purchase to `state`, refusing a move data-model.md § 2 does not allow. A terminal
  state clears the Pix code and its QR address (R-14).
  """
  @spec transition_changeset(t(), atom()) :: Ecto.Changeset.t()
  def transition_changeset(%__MODULE__{} = purchase, state) do
    purchase |> change() |> transition_to(state)
  end

  defp transition_to(changeset, state) do
    from = changeset.data.state

    cond do
      from == state ->
        changeset

      transition?(from, state) ->
        changeset
        |> put_change(:state, state)
        |> clear_pix_on_terminal(state)

      true ->
        add_error(changeset, :state, "cannot change from #{from} to #{state}")
    end
  end

  defp clear_pix_on_terminal(changeset, state) when state in @terminal,
    do: change(changeset, pix_code: nil, pix_qr_url: nil)

  defp clear_pix_on_terminal(changeset, _state), do: changeset

  defp validate_pix_only_brl(changeset) do
    if get_field(changeset, :method) == :pix and get_field(changeset, :currency) != :brl,
      do: add_error(changeset, :method, "pix is only available in brl"),
      else: changeset
  end

  defp validate_amount(changeset) do
    case get_field(changeset, :amount) do
      amount when is_integer(amount) and amount > 0 -> changeset
      _ -> add_error(changeset, :amount, "must be greater than 0")
    end
  end

  defp validate_required_field(changeset, field) do
    if is_nil(get_field(changeset, field)),
      do: add_error(changeset, field, "can't be blank", validation: :required),
      else: changeset
  end

  defp clear_reminder_opt_in_for_card(changeset) do
    if get_field(changeset, :method) == :card,
      do: put_change(changeset, :pix_reminder_opt_in, false),
      else: changeset
  end

  defp validate_https(changeset, field) do
    validate_change(changeset, field, fn _, value ->
      if is_binary(value) and String.starts_with?(value, "https://"),
        do: [],
        else: [{field, "must be an https address"}]
    end)
  end
end
