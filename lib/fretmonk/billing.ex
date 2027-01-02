defmodule Fretmonk.Billing do
  @moduledoc """
  Buying Pro (spec 070): purchases, the once-only application of verified payments, and the
  paid period. Contract: `specs/070-subscribe-to-pro/contracts/billing-api.md`.

  The owner-checked read of a purchase, the issue list, the PubSub topic, the summary, the card and
  Pix purchases, the once-only apply path and the end of paid periods live here.
  `users.tier` is written by this context only (data-model.md § 8).
  """
  import Ecto.Query, only: [from: 2]

  alias Fretmonk.Accounts.{Scope, User}
  alias Fretmonk.{Clock, Entitlements, Repo}
  alias Fretmonk.Billing.Sales

  alias Fretmonk.Billing.{
    Payment,
    PaymentEvent,
    PaymentIssue,
    Period,
    PlanSwitch,
    Provider,
    ProEntitlement,
    Purchase,
    RenewalGrace,
    Subscription,
    SubscriptionEmail,
    SubscriptionEvent,
    Tier,
    Trials
  }

  alias Fretmonk.Billing.Workers.{
    ApplyEvent,
    CancelDeletedSubscription,
    CancelDuplicateSubscription,
    CancelEndedSubscription,
    DeliverPaymentConfirmation,
    DeliverSubscriptionEmail,
    ReconcileSubscription,
    VoidPurchase
  }

  @tail_days 7

  @type choice :: %{
          plan: Entitlements.plan(),
          currency: Entitlements.currency(),
          method: :card | :pix
        }
  @type current :: %{
          plan: Entitlements.plan() | nil,
          currency: Entitlements.currency() | nil,
          amount: pos_integer() | nil,
          method: :card | :pix | nil,
          renews?: boolean(),
          next_charge_at: DateTime.t() | nil,
          ends_at: DateTime.t() | nil
        }
  @type summary :: %{
          amount: pos_integer(),
          currency: Entitlements.currency(),
          plan: Entitlements.plan(),
          method: :card | :pix,
          renews?: boolean(),
          starts_at: DateTime.t(),
          next_charge_at: DateTime.t() | nil,
          ends_at: DateTime.t() | nil
        }

  @doc """
  True when the product can cancel a subscription itself (spec 071, FR-016; spec 072 contracts/
  trial-api.md). The one reader of the `:cancel_in_product` capability: `Sales.openable?/0` and
  the opening action both ask here.
  """
  @spec cancel_in_product?() :: boolean()
  def cancel_in_product?, do: Application.get_env(:fretmonk, :cancel_in_product, false) == true

  @doc """
  The PubSub topic of one account: `{:purchase_updated, purchase_id}` and `{:tier_changed, :pro}`
  are broadcast on it after a commit.
  """
  @spec topic(Ecto.UUID.t()) :: String.t()
  def topic(user_id) when is_binary(user_id), do: "billing:user:#{user_id}"

  @doc "Subscribes the caller to the scope's account topic."
  @spec subscribe(Scope.t()) :: :ok | {:error, term()}
  def subscribe(%Scope{user: %{id: user_id}}),
    do: Phoenix.PubSub.subscribe(Fretmonk.PubSub, topic(user_id))

  @doc """
  What the plans page shows the account (contracts/billing-api.md): `{:current, current}` while
  the account has a live subscription or paid Pro with more than 7 days to run (FR-018, no
  purchase control); `{:pix_pending, purchase}` while it has a Pix code still valid; else
  `{:offers, offers}`, which carries `tail_of`, the end of the Pix period when the account is
  inside its last 7 days (FR-019), else `nil`. An account that is on Pro without having paid (a
  trial) and an account whose Pro ended get the offers.
  """
  @spec plan_view(Scope.t(), DateTime.t()) ::
          {:current, current()}
          | {:offers, %{tail_of: DateTime.t() | nil}}
          | {:pix_pending, Purchase.t()}
  def plan_view(%Scope{user: %{id: user_id}} = scope, now \\ Clock.utc_now()) do
    with nil <- current_plan(user_id, now),
         nil <- running_pix(user_id, now) do
      {:offers, %{tail_of: pix_tail(scope, now)}}
    else
      %Purchase{} = purchase -> {:pix_pending, purchase}
      %{} = current -> {:current, current}
    end
  end

  # A live subscription wins: its row holds the plan, the price and the next charge. Without one,
  # Pro paid for more than 7 days ahead (a Pix period) shows when it ends; the plan and the price
  # are those of the account's last paid purchase, when there is one.
  defp current_plan(user_id, now) do
    case live_subscription(user_id) do
      %Subscription{} = subscription ->
        %{
          plan: subscription.plan,
          currency: subscription.currency,
          amount: subscription.amount,
          method: :card,
          renews?: true,
          next_charge_at: subscription.current_period_end,
          ends_at: nil
        }

      nil ->
        paid_period_current(user_id, now)
    end
  end

  defp paid_period_current(user_id, now) do
    limit = DateTime.add(now, @tail_days, :day)

    paid_until =
      Repo.one(from e in ProEntitlement, where: e.user_id == ^user_id, select: e.paid_until)

    with %DateTime{} <- paid_until,
         :gt <- DateTime.compare(paid_until, limit) do
      purchase =
        Repo.one(
          from p in Purchase,
            where: p.user_id == ^user_id and p.state == :paid,
            order_by: [desc: p.updated_at, desc: p.id],
            limit: 1
        )

      %{
        plan: purchase && purchase.plan,
        currency: purchase && purchase.currency,
        amount: purchase && purchase.amount,
        method: purchase && purchase.method,
        renews?: false,
        next_charge_at: nil,
        ends_at: paid_until
      }
    else
      _ -> nil
    end
  end

  defp running_pix(user_id, now) do
    Repo.one(
      from p in Purchase,
        where:
          p.user_id == ^user_id and p.method == :pix and p.state == :awaiting_payment and
            p.expires_at > ^now,
        order_by: [desc: p.inserted_at, desc: p.id],
        limit: 1
    )
  end

  @doc """
  The exact values the summary before paying shows and the purchase will use (FR-003, FR-004,
  FR-019): the amount is the configured price, never recomputed elsewhere.

    * card renews: `next_charge_at` is one period after `starts_at`;
    * Pix never renews: `ends_at` is one period after `starts_at`;
    * inside the last 7 days of a Pix period, `starts_at` is that period's end, so no paid day is
      lost and no period overlaps; otherwise it is `now`.

  `{:error, :price_unset}` when the team has not set the price, `{:error, :invalid_choice}` for a
  value outside the fixed ones or Pix outside reais (FR-005).
  """
  @spec summary(choice(), Scope.t(), DateTime.t()) ::
          {:ok, summary()} | {:error, :price_unset | :invalid_choice}
  def summary(choice, scope, now \\ Clock.utc_now())

  def summary(%{plan: plan, currency: currency, method: method}, %Scope{} = scope, now)
      when plan in [:monthly, :yearly] and currency in [:usd, :brl] and method in [:card, :pix] do
    with :ok <- check_method(method, currency),
         {:ok, amount} <- price(currency, plan) do
      starts_at = pix_tail(scope, now) || now
      renews? = method == :card
      ends = Period.add(starts_at, plan)

      {:ok,
       %{
         amount: amount,
         currency: currency,
         plan: plan,
         method: method,
         renews?: renews?,
         starts_at: starts_at,
         next_charge_at: if(renews?, do: ends),
         ends_at: if(renews?, do: nil, else: ends)
       }}
    end
  end

  def summary(_choice, _scope, _now), do: {:error, :invalid_choice}

  defp check_method(:pix, :usd), do: {:error, :invalid_choice}
  defp check_method(_method, _currency), do: :ok

  defp price(currency, plan) do
    case Entitlements.price(currency, plan) do
      {:ok, amount} -> {:ok, amount}
      :unset -> {:error, :price_unset}
    end
  end

  # The end of the account's Pix period when `now` is inside its last 7 days and no card
  # subscription is live; otherwise nil.
  defp pix_tail(%Scope{user: %{id: user_id}}, now) do
    limit = DateTime.add(now, @tail_days, :day)

    paid_until =
      Repo.one(
        from e in ProEntitlement,
          where: e.user_id == ^user_id and e.source == :pix,
          select: e.paid_until
      )

    with %DateTime{} <- paid_until,
         :gt <- DateTime.compare(paid_until, now),
         false <- DateTime.compare(paid_until, limit) == :gt,
         false <- live_subscription?(user_id) do
      paid_until
    else
      _ -> nil
    end
  end

  defp live_subscription?(user_id), do: not is_nil(live_subscription(user_id))

  defp live_subscription(user_id) do
    Repo.one(
      from s in Subscription,
        where: s.user_id == ^user_id and s.state in [:active, :past_due],
        order_by: [desc: s.inserted_at, desc: s.id],
        limit: 1
    )
  end

  @doc """
  Starts a purchase by card (contracts/billing-api.md). Everything that can be refused is checked
  before anything is written; the company is called inside the transaction that holds the
  account's row, so an error from it leaves no purchase behind (FR-021, FR-026). Earlier unpaid
  purchases of the account, whatever their method, are voided after the commit (R-09). Inside the
  last 7 days of a Pix period the first card charge is deferred to the period's end (FR-019).

  `choice` is `%{plan, currency, method, age_confirmed: true}`; the price is the configured one at
  this moment (FR-004). `{:ok, %{redirect_url: url}}` sends the buyer to the company's page.

  By Pix (`method: :pix`, reais only) the answer is `{:ok, purchase}`: the code and QR address
  are on the purchase until it ends and it expires `pix_code_ttl_s` (30 minutes) after the start
  (FR-010). `pix_reminder_opt_in` is stored as given, `false` when absent; card ignores it.
  """
  @spec start_purchase(Scope.t(), map()) ::
          {:ok, %{redirect_url: String.t()}}
          | {:ok, Purchase.t()}
          | {:error,
             :sales_closed
             | :age_not_confirmed
             | :already_pro
             | :price_unset
             | :invalid_choice
             | Provider.error()}
  def start_purchase(%Scope{user: %{id: _}} = scope, %{} = choice) do
    now = Clock.utc_now()

    with :ok <- check_age(choice),
         {:ok, summary} <- summary(Map.take(choice, [:plan, :currency, :method]), scope, now),
         :ok <- check_sales_open() do
      case summary.method do
        :card -> start_card_purchase(scope, summary, now)
        :pix -> start_pix_purchase(scope, summary, now, choice[:pix_reminder_opt_in] == true)
      end
    end
  end

  def start_purchase(_scope, _choice), do: {:error, :invalid_choice}

  defp check_age(%{age_confirmed: true}), do: :ok
  defp check_age(_choice), do: {:error, :age_not_confirmed}

  defp check_sales_open, do: if(Sales.open?(), do: :ok, else: {:error, :sales_closed})

  defp start_card_purchase(%Scope{user: %{id: user_id}}, summary, now) do
    result =
      Repo.transaction(fn ->
        user = lock_account(user_id)

        with :ok <- check_not_pro(user, summary, now),
             earlier = awaiting_purchase_ids(user_id),
             {:ok, purchase} <- insert_purchase(user, summary, now),
             {:ok, checkout} <- start_checkout(user, purchase, summary),
             _purchase = confirm_started(purchase, checkout) do
          for id <- earlier, do: Oban.insert!(VoidPurchase.new(%{"purchase_id" => id}))
          Map.take(checkout, [:redirect_url])
        else
          {:error, reason} -> Repo.rollback(reason)
        end
      end)

    case result do
      {:ok, %{redirect_url: url}} ->
        {:ok, %{redirect_url: url}}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp start_pix_purchase(%Scope{user: %{id: user_id}}, summary, now, opt_in?) do
    ttl_s = pix_code_ttl_s()

    result =
      Repo.transaction(fn ->
        user = lock_account(user_id)

        with :ok <- check_not_pro(user, summary, now),
             earlier = awaiting_purchase_ids(user_id),
             {:ok, purchase} <- insert_purchase(user, summary, now, opt_in?),
             {:ok, pix} <- Provider.adapter().start_pix(purchase, ttl_s) do
          purchase = confirm_pix(purchase, pix, now, ttl_s)
          for id <- earlier, do: Oban.insert!(VoidPurchase.new(%{"purchase_id" => id}))
          purchase
        else
          {:error, reason} -> Repo.rollback(reason)
        end
      end)

    case result do
      {:ok, %Purchase{} = purchase} -> {:ok, purchase}
      {:error, reason} -> {:error, reason}
    end
  end

  defp confirm_pix(purchase, pix, now, ttl_s) do
    purchase
    |> Purchase.provider_changeset(%{
      provider_payment_ref: pix.payment_ref,
      pix_code: pix.code,
      pix_qr_url: pix.qr_url,
      expires_at: now |> DateTime.add(ttl_s, :second) |> DateTime.truncate(:second)
    })
    |> Repo.update!()
  end

  defp pix_code_ttl_s do
    :fretmonk
    |> Application.get_env(Fretmonk.Billing, [])
    |> Keyword.get(:pix_code_ttl_s, 1800)
  end

  @doc """
  A new Pix code after the last one expired or was lost (contracts/billing-api.md): the same
  choice as the account's latest Pix purchase, started like `start_purchase/2`, which voids every
  earlier unpaid code so at most one is usable (FR-011). `{:error, :invalid_choice}` when the
  account never started a Pix purchase.
  """
  @spec new_pix_code(Scope.t()) :: {:ok, Purchase.t()} | {:error, atom()}
  def new_pix_code(%Scope{user: %{id: user_id}} = scope) do
    last =
      Repo.one(
        from p in Purchase,
          where: p.user_id == ^user_id and p.method == :pix,
          order_by: [desc: p.inserted_at, desc: p.id],
          limit: 1
      )

    case last do
      %Purchase{} = last ->
        start_purchase(scope, %{
          plan: last.plan,
          currency: last.currency,
          method: :pix,
          age_confirmed: not is_nil(last.age_confirmed_at),
          pix_reminder_opt_in: last.pix_reminder_opt_in
        })

      nil ->
        {:error, :invalid_choice}
    end
  end

  # A buyer is refused when a subscription is live or paid Pro has more than 7 days to run; inside
  # the last 7 days of a Pix period the purchase is welcome, and so is one from an account that is
  # on Pro without having paid, whose paid period then counts from the payment (FR-018, FR-019).
  defp check_not_pro(%User{id: user_id}, _summary, now) do
    if live_subscription?(user_id) or not is_nil(paid_period_current(user_id, now)),
      do: {:error, :already_pro},
      else: :ok
  end

  defp awaiting_purchase_ids(user_id) do
    Repo.all(
      from p in Purchase,
        where: p.user_id == ^user_id and p.state == :awaiting_payment,
        select: p.id
    )
  end

  defp insert_purchase(%User{id: user_id}, summary, now, opt_in? \\ false) do
    %Purchase{
      user_id: user_id,
      amount: summary.amount,
      age_confirmed_at: DateTime.truncate(now, :second),
      provider: provider_name(),
      starts_at: deferred_start(summary, now)
    }
    |> Purchase.create_changeset(%{
      plan: summary.plan,
      method: summary.method,
      currency: summary.currency,
      pix_reminder_opt_in: opt_in?
    })
    |> Repo.insert()
    |> case do
      {:ok, purchase} -> {:ok, purchase}
      {:error, _changeset} -> {:error, :invalid_choice}
    end
  end

  defp deferred_start(summary, now),
    do: if(DateTime.compare(summary.starts_at, now) == :gt, do: summary.starts_at)

  defp start_checkout(user, purchase, _summary) do
    base = FretmonkWeb.Endpoint.url() <> "/account/pro/return?purchase=" <> purchase.id

    Provider.adapter().start_card_checkout(purchase, %{
      success_url: base,
      cancel_url: base <> "&canceled=1",
      email: user.email,
      defer_until: purchase.starts_at
    })
  end

  defp confirm_started(purchase, %{session_ref: ref}) do
    purchase
    |> Purchase.provider_changeset(%{provider_session_ref: ref})
    |> Repo.update!()
  end

  # -- periods and Pix codes ----------------------------------------------------------------

  @doc """
  Moves to Free the Pro accounts whose paid period ran out (FR-020, R-07) and returns how many.
  Only while sales are open (FR-017: with sales closed nothing changes), only accounts that ever
  paid (a row in `pro_entitlements`), and never an account `Tier.desired/2` keeps on Pro: a live
  subscription, a renewal grace or a trial that has not ended (spec 072, FR-017).
  Each account is locked and re-checked, so a payment applied meanwhile wins. `{:tier_changed,
  :free}` is broadcast after each commit.
  """
  @spec end_paid_periods(DateTime.t()) :: non_neg_integer()
  def end_paid_periods(now \\ Clock.utc_now()) do
    if Sales.open?() do
      ids =
        Repo.all(
          from u in User,
            join: e in ProEntitlement,
            on: e.user_id == u.id,
            where: u.tier == :pro and e.paid_until <= ^now,
            select: u.id
        )

      ids |> Enum.filter(&end_period(&1, now)) |> length()
    else
      0
    end
  end

  defp end_period(user_id, now) do
    {:ok, ended?} =
      Repo.transaction(fn ->
        user = lock_account(user_id)
        entitlement = lock_entitlement(user_id)

        if user && user.tier == :pro && entitlement &&
             DateTime.compare(entitlement.paid_until, now) != :gt &&
             Tier.desired(user_id, now) == :free do
          user |> Ecto.Changeset.change(tier: :free) |> Repo.update!()
          record_pro_end(entitlement, user_id, now)
          true
        else
          false
        end
      end)

    if ended?,
      do: Phoenix.PubSub.broadcast(Fretmonk.PubSub, topic(user_id), {:tier_changed, :free})

    ended?
  end

  # Why and when Pro ended, for the Subscription screen (spec 071, data-model.md § 6): the
  # subscription's own ending when there is one, else the end of a Pix period.
  defp record_pro_end(%ProEntitlement{} = entitlement, user_id, now) do
    entitlement
    |> ProEntitlement.changeset(%{
      pro_ended_at: DateTime.truncate(now, :second),
      pro_ended_reason: pro_end_reason(user_id)
    })
    |> Repo.update!()
  end

  defp pro_end_reason(user_id) do
    subscription =
      Repo.one(
        from s in Subscription,
          where: s.user_id == ^user_id and s.state != :incomplete,
          order_by: [desc: s.inserted_at],
          limit: 1
      )

    case subscription do
      %Subscription{ended_reason: reason} when reason in [:cancelled, :renewal_failed] -> reason
      %Subscription{cancel_effective_at: %DateTime{}} -> :cancelled
      _pix_or_other -> :pix_ended
    end
  end

  @doc """
  Expires the Pix codes past their time (FR-010): the purchase becomes `expired`, its code and QR
  address are cleared (R-14) and the account is told on its topic. A payment that still arrives
  is honored by `apply_event/1`. Returns how many expired.
  """
  @spec expire_pix_codes(DateTime.t()) :: non_neg_integer()
  def expire_pix_codes(now \\ Clock.utc_now()) do
    ids =
      Repo.all(
        from p in Purchase,
          where: p.method == :pix and p.state == :awaiting_payment and p.expires_at <= ^now,
          select: p.id
      )

    ids |> Enum.filter(&expire_pix/1) |> length()
  end

  defp expire_pix(id) do
    {:ok, expired} =
      Repo.transaction(fn ->
        purchase = Repo.one(from p in Purchase, where: p.id == ^id, lock: "FOR UPDATE")

        if purchase && purchase.state == :awaiting_payment do
          purchase |> Purchase.transition_changeset(:expired) |> Repo.update!()
        end
      end)

    if expired, do: broadcast_purchase(expired)
    not is_nil(expired)
  end

  # -- Pix reminders --------------------------------------------------------------------------

  @doc """
  The entitlements a Pix reminder is due for (research R-10): opted in and not stopped, paid
  until within the next 7 days, no live card subscription, and not yet reminded for this end.
  Returns `[{user_id, paid_until}]`.
  """
  @spec pix_reminders_due(DateTime.t()) :: [{Ecto.UUID.t(), DateTime.t()}]
  def pix_reminders_due(now \\ Clock.utc_now()) do
    limit = DateTime.add(now, @tail_days, :day)

    from(e in ProEntitlement,
      where:
        e.source == :pix and not is_nil(e.pix_reminders_on_at) and is_nil(e.pix_reminders_off_at) and
          e.paid_until > ^now and e.paid_until <= ^limit and
          (is_nil(e.pix_reminder_for) or e.pix_reminder_for != e.paid_until),
      select: {e.user_id, e.paid_until}
    )
    |> Repo.all()
    |> Enum.reject(fn {user_id, _paid_until} -> live_subscription?(user_id) end)
  end

  @doc """
  The reminder about to be sent for `user_id` and `paid_until`, or `nil` when it is no longer due
  (stopped, paid again, subscribed, already sent). Used by the delivery job at send time.
  """
  @spec pix_reminder_details(Ecto.UUID.t(), DateTime.t(), DateTime.t()) ::
          %{user: User.t(), paid_until: DateTime.t(), stop_url: String.t()} | nil
  def pix_reminder_details(user_id, paid_until, now \\ Clock.utc_now()) do
    with {user_id, ^paid_until} <-
           Enum.find(pix_reminders_due(now), &match?({^user_id, ^paid_until}, &1)),
         %User{} = user <- Repo.get(User, user_id) do
      %{user: user, paid_until: paid_until, stop_url: pix_reminder_stop_url(user_id)}
    else
      _no_longer_due -> nil
    end
  end

  @doc "Records that the reminder for this end of Pro was sent (one reminder per end)."
  @spec mark_pix_reminded(Ecto.UUID.t(), DateTime.t()) :: :ok
  def mark_pix_reminded(user_id, paid_until) do
    Repo.update_all(
      from(e in ProEntitlement, where: e.user_id == ^user_id and e.paid_until == ^paid_until),
      set: [pix_reminder_for: paid_until]
    )

    :ok
  end

  @doc """
  The personal link that stops Pix reminders. The token is derived from the account and the
  server secret, so every email of the account carries the same working link; only its SHA-256 is
  stored (`reminder_off_token_hash`, R-10).
  """
  @spec pix_reminder_stop_url(Ecto.UUID.t()) :: String.t()
  def pix_reminder_stop_url(user_id) do
    token = reminder_off_token(user_id)

    Repo.update_all(
      from(e in ProEntitlement, where: e.user_id == ^user_id),
      set: [reminder_off_token_hash: token_hash(token)]
    )

    FretmonkWeb.Endpoint.url() <> "/pro/reminders/off/" <> token
  end

  defp reminder_off_token(user_id) do
    secret = FretmonkWeb.Endpoint.config(:secret_key_base)

    :hmac
    |> :crypto.mac(:sha256, secret, "pix-reminder-off:" <> user_id)
    |> Base.url_encode64(padding: false)
  end

  defp token_hash(token), do: :crypto.hash(:sha256, token)

  @doc """
  The language of the account a stop-link `token` belongs to, without changing anything (the
  confirmation page of the `GET`), or `:error` for a token that matches nothing.
  """
  @spec pix_reminder_off_locale(term()) :: {:ok, String.t() | nil} | :error
  def pix_reminder_off_locale(token) when is_binary(token) do
    case find_by_off_token(token) do
      %{user_id: user_id} ->
        {:ok, Repo.one(from u in User, where: u.id == ^user_id, select: u.locale)}

      nil ->
        :error
    end
  end

  def pix_reminder_off_locale(_token), do: :error

  @doc """
  Stops the Pix reminders of the account a stop-link `token` belongs to (`POST` of the stop page).
  Only `pix_reminders_off_at` changes: Pro, the tier and the period stay. `{:ok, locale}` or
  `:error` for a token that matches nothing.
  """
  @spec turn_off_pix_reminders(term()) :: {:ok, String.t() | nil} | :error
  def turn_off_pix_reminders(token) when is_binary(token) do
    with %ProEntitlement{} = entitlement <- find_by_off_token(token) do
      if is_nil(entitlement.pix_reminders_off_at) do
        entitlement
        |> Ecto.Changeset.change(
          pix_reminders_off_at: DateTime.truncate(Clock.utc_now(), :second)
        )
        |> Repo.update!()
      end

      pix_reminder_off_locale(token)
    else
      nil -> :error
    end
  end

  def turn_off_pix_reminders(_token), do: :error

  defp find_by_off_token(token) when byte_size(token) <= 128,
    do: Repo.get_by(ProEntitlement, reminder_off_token_hash: token_hash(token))

  defp find_by_off_token(_token), do: nil

  @doc """
  What the page after the company's page shows for the account's purchase (contracts/http-routes.md
  § 2): `{:confirming, purchase}` while the confirmation is pending, `{:paid, details}` with plan,
  amount, currency and the next charge or end date, `{:refused, purchase}`, or `:offers` for a
  cancelled, expired, voided, unknown or another account's purchase. Never starts a purchase.
  """
  @spec return_view(Scope.t(), term()) ::
          :offers
          | {:confirming, Purchase.t()}
          | {:refused, Purchase.t()}
          | {:paid, map()}
  def return_view(scope, id) do
    case get_purchase(scope, id) do
      %Purchase{state: state} = purchase when state in [:started, :awaiting_payment] ->
        {:confirming, purchase}

      %Purchase{state: :paid} = purchase ->
        {:paid, paid_details(purchase)}

      %Purchase{state: :refused} = purchase ->
        {:refused, purchase}

      _other ->
        :offers
    end
  end

  defp paid_details(purchase) do
    covers_until =
      Repo.one(
        from p in Payment,
          where: p.purchase_id == ^purchase.id,
          order_by: [asc: p.paid_at],
          limit: 1,
          select: p.covers_until
      )

    renews? = purchase.method == :card

    %{
      plan: purchase.plan,
      amount: purchase.amount,
      currency: purchase.currency,
      method: purchase.method,
      renews?: renews?,
      next_charge_at: if(renews?, do: covers_until),
      ends_at: if(renews?, do: nil, else: covers_until)
    }
  end

  @doc """
  The account's purchase, or `nil` for an unknown id, a malformed id or another account's purchase
  (owner check, constitution Principle II). The answer never tells these apart.
  """
  @spec get_purchase(Scope.t(), term()) :: Purchase.t() | nil
  def get_purchase(%Scope{user: %{id: user_id}}, id) do
    with id when is_binary(id) <- id,
         {:ok, id} <- Ecto.UUID.cast(id) do
      Repo.one(from p in Purchase, where: p.id == ^id and p.user_id == ^user_id)
    else
      _ -> nil
    end
  end

  def get_purchase(_scope, _id), do: nil

  @doc "True when the account has at least one payment (spec 071, FR-001)."
  @spec ever_paid?(Scope.t()) :: boolean()
  def ever_paid?(%Scope{user: %{id: user_id}}),
    do: Repo.exists?(from p in Payment, where: p.user_id == ^user_id)

  def ever_paid?(_scope), do: false

  @doc """
  What `/account/subscription` does for the account (FR-001): `:screen` once it has paid,
  whatever the sales state; else `:plans_page` while sales are open and `:not_found` when closed.
  """
  @spec subscription_access(Scope.t()) :: :screen | :plans_page | :not_found
  def subscription_access(scope) do
    cond do
      ever_paid?(scope) -> :screen
      Sales.open?() -> :plans_page
      true -> :not_found
    end
  end

  @doc """
  The Subscription screen, read from the account's rows only (data-model.md § 9). `kind` is
  `:card` (a live card subscription), `:pix` (a running Pix period) or `:ended`; `state` is
  `:active`, `:cancelled`, `:past_due` or `:ended`. `last_known` is `false`: only a refresh that
  failed sets it (in the screen).
  """
  @spec subscription_view(Scope.t(), DateTime.t()) :: map()
  def subscription_view(%Scope{user: %{id: user_id}}, now \\ Clock.utc_now()) do
    entitlement = Repo.get_by(ProEntitlement, user_id: user_id)

    payments =
      Repo.all(
        from p in Payment, where: p.user_id == ^user_id, order_by: [desc: p.paid_at, desc: p.id]
      )

    live = live_subscription(user_id)

    subscription =
      live ||
        Repo.one(
          from s in Subscription,
            where: s.user_id == ^user_id and s.state == :ended,
            order_by: [desc: s.inserted_at, desc: s.id],
            limit: 1
        )

    paid_until = entitlement && entitlement.paid_until
    covered? = match?(%DateTime{}, paid_until) and DateTime.compare(paid_until, now) == :gt

    kind =
      cond do
        live -> :card
        covered? and pix_latest?(payments) -> :pix
        true -> :ended
      end

    build_view(kind, %{
      subscription: subscription,
      entitlement: entitlement,
      latest: List.first(payments),
      covered?: covered?,
      paid_until: paid_until,
      payments: Enum.map(payments, &payment_row/1)
    })
  end

  @doc """
  Reads the company's copy of the owner's live subscription and returns the screen's view after
  correcting any drift (R-09, FR-022, FR-023). A difference is written to the row and recorded as
  one `mismatch` issue. When the company does not answer within `provider_wait_ms`, nothing is
  written, a `ReconcileSubscription` job reads it later, and the screen shows what it has as last
  known. An account without a live subscription has nothing to read.
  """
  @spec refresh(Scope.t()) :: {:ok, map()} | {:error, :provider_unavailable}
  def refresh(%Scope{user: %{id: user_id}} = scope) do
    case live_subscription(user_id) do
      %Subscription{id: id, provider_subscription_ref: ref} = subscription when is_binary(ref) ->
        seen = drift_fields(subscription)

        case Provider.call(:fetch_subscription, [ref]) do
          {:ok, remote} when is_map(remote) ->
            _ = correct_drift(id, remote, seen)
            {:ok, subscription_view(scope)}

          _unconfirmed ->
            Oban.insert(ReconcileSubscription.new(%{"subscription_id" => id}))
            {:error, :provider_unavailable}
        end

      _nothing_to_read ->
        {:ok, subscription_view(scope)}
    end
  end

  defp pix_latest?([%Payment{method: :pix} | _]), do: true
  defp pix_latest?(_payments), do: false

  defp build_view(kind, ctx) do
    %{subscription: subscription, latest: latest} = ctx
    source = subscription || latest

    %{
      kind: kind,
      plan: source && source.plan,
      currency: source && source.currency,
      amount: source && source.amount,
      method:
        if(kind == :pix or (latest && latest.method == :pix && is_nil(subscription)),
          do: :pix,
          else: :card
        ),
      method_label: method_label(kind, source),
      state: view_state(kind, subscription),
      next_charge_at: view_next_charge(kind, subscription),
      ends_at: view_ends_at(kind, subscription, ctx),
      cancel_effective_at: if(kind == :card, do: subscription.cancel_effective_at),
      switch: if(kind == :card, do: scheduled_switch(subscription)),
      grace: if(kind == :card, do: open_grace(subscription)),
      ended_reason: view_ended_reason(kind, subscription, ctx.entitlement),
      ended_at: view_ended_at(kind, subscription, ctx.entitlement),
      last_period_end: if(subscription, do: subscription.current_period_end),
      payments: ctx.payments,
      last_known: false
    }
    |> put_actions()
  end

  defp view_state(:ended, _subscription), do: :ended
  defp view_state(:pix, _subscription), do: :active
  defp view_state(:card, %Subscription{state: :past_due}), do: :past_due
  defp view_state(:card, %Subscription{cancel_effective_at: %DateTime{}}), do: :cancelled
  defp view_state(:card, _subscription), do: :active

  defp view_next_charge(:card, %Subscription{state: :active, cancel_effective_at: nil} = s),
    do: s.current_period_end

  defp view_next_charge(_kind, _subscription), do: nil

  # "Pro until DATE": a cancellation, a Pix period, or Pro still covered after the subscription
  # ended (a late payment, FR-011).
  defp view_ends_at(:card, %Subscription{cancel_effective_at: %DateTime{} = at}, _ctx), do: at
  defp view_ends_at(:pix, _subscription, ctx), do: ctx.paid_until
  defp view_ends_at(:ended, _subscription, %{covered?: true, paid_until: until}), do: until
  defp view_ends_at(_kind, _subscription, _ctx), do: nil

  defp view_ended_reason(:ended, %Subscription{ended_reason: reason}, _entitlement)
       when not is_nil(reason),
       do: reason

  defp view_ended_reason(:ended, _subscription, %ProEntitlement{pro_ended_reason: reason})
       when not is_nil(reason),
       do: reason

  defp view_ended_reason(:ended, _subscription, _entitlement), do: :pix_ended
  defp view_ended_reason(_kind, _subscription, _entitlement), do: nil

  defp view_ended_at(:ended, _subscription, %ProEntitlement{pro_ended_at: %DateTime{} = at}),
    do: at

  defp view_ended_at(:ended, %Subscription{ended_at: %DateTime{} = at}, _entitlement), do: at
  defp view_ended_at(:ended, _subscription, %ProEntitlement{paid_until: %DateTime{} = at}), do: at
  defp view_ended_at(_kind, _subscription, _entitlement), do: nil

  defp method_label(:pix, _source), do: "Pix"
  defp method_label(_kind, %{card_brand: brand, card_last4: last4}), do: card_label(brand, last4)
  defp method_label(_kind, _source), do: nil

  defp card_label(brand, last4) when is_binary(brand) and is_binary(last4),
    do: "#{brand |> String.replace("_", " ") |> String.capitalize()} •••• #{last4}"

  defp card_label(_brand, _last4), do: nil

  defp scheduled_switch(%Subscription{id: id}) do
    Repo.one(from s in PlanSwitch, where: s.subscription_id == ^id and s.state == :scheduled)
  end

  defp open_grace(%Subscription{state: :past_due, id: id}) do
    Repo.one(
      from g in RenewalGrace,
        where: g.subscription_id == ^id and is_nil(g.outcome),
        order_by: [desc: g.due_at],
        limit: 1
    )
  end

  defp open_grace(_subscription), do: nil

  defp payment_row(%Payment{} = payment) do
    %{
      id: payment.id,
      paid_at: payment.paid_at,
      plan: payment.plan,
      covers_from: payment.covers_from,
      covers_until: payment.covers_until,
      amount: payment.amount,
      currency: payment.currency,
      method: payment.method,
      method_label:
        if(payment.method == :pix,
          do: "Pix",
          else: card_label(payment.card_brand, payment.card_last4)
        ),
      state: payment.state
    }
  end

  defp put_actions(%{kind: kind, state: state} = view) do
    actions =
      case {kind, state} do
        {:card, :active} ->
          [:cancel, if(view.switch, do: :undo_switch, else: :switch), :change_card]

        {:card, :past_due} ->
          [if(view.cancel_effective_at, do: :undo_cancel, else: :cancel), :change_card]

        {:card, :cancelled} ->
          [:undo_cancel, :change_card]

        _pix_or_ended ->
          if Sales.open?(), do: [:buy_again], else: []
      end

    Map.put(view, :actions, actions)
  end

  @doc """
  One receipt, read from the account's own payment rows: `%{payment, seller, method_label, state}`
  or `nil` for an unknown id, a malformed id or another account's payment (FR-004; the answer
  never tells these apart). Does not depend on the sales state.
  """
  @spec get_receipt(Scope.t(), term()) :: map() | nil
  def get_receipt(%Scope{user: %{id: user_id}}, id) do
    with id when is_binary(id) <- id,
         {:ok, id} <- Ecto.UUID.cast(id),
         %Payment{} = payment <-
           Repo.one(from p in Payment, where: p.id == ^id and p.user_id == ^user_id) do
      %{
        payment: payment,
        seller: Entitlements.seller(),
        method_label: payment_row(payment).method_label,
        state: payment.state
      }
    else
      _ -> nil
    end
  end

  def get_receipt(_scope, _id), do: nil

  # -- deleting the account and exporting the data (spec 071, US6) ------------------------------

  @doc """
  What the account deletion screen must say about money (FR-019): `:subscription_ends` while the
  account has a subscription that has not ended (active, cancelled at its period end, or in a
  grace), `:none` otherwise. A Pix period has no subscription and needs no such paragraph.
  """
  @spec delete_notice(Scope.t()) :: :subscription_ends | :none
  def delete_notice(%Scope{user: %{id: user_id}}),
    do: if(live_subscription?(user_id), do: :subscription_ends, else: :none)

  def delete_notice(_scope), do: :none

  @doc """
  The subscription and the payments of `user` as plain data for the data export (FR-021, R-11):
  `%{subscriptions: [map], payments: [map]}`, oldest first, dates as UTC ISO 8601 strings, plan,
  state and method as strings. Never the card's short form, a company reference or a Pix code
  (FR-016). A subscription that never got paid (`incomplete`) is not listed; an account that never
  paid gets two empty lists.
  """
  @spec export(User.t()) :: %{subscriptions: [map()], payments: [map()]}
  def export(%User{id: user_id}) do
    subscriptions =
      Repo.all(
        from s in Subscription,
          where: s.user_id == ^user_id and s.state != :incomplete,
          order_by: [asc: s.inserted_at, asc: s.id]
      )

    payments =
      Repo.all(
        from p in Payment,
          where: p.user_id == ^user_id,
          order_by: [asc: p.paid_at, asc: p.id]
      )

    %{
      subscriptions: Enum.map(subscriptions, &export_subscription/1),
      payments: Enum.map(payments, &export_payment/1)
    }
  end

  defp export_subscription(%Subscription{} = s) do
    %{
      plan: export_text(s.plan),
      state: export_text(s.state),
      currency: export_text(s.currency),
      amount: s.amount,
      started_at: export_time(s.inserted_at),
      current_period_end: export_time(s.current_period_end),
      next_charge_at: export_time(view_next_charge(:card, s)),
      cancel_effective_at: export_time(s.cancel_effective_at),
      ended_at: export_time(s.ended_at),
      ended_reason: export_text(s.ended_reason),
      scheduled_switch: export_switch(s)
    }
  end

  defp export_switch(%Subscription{} = subscription) do
    case scheduled_switch(subscription) do
      %PlanSwitch{} = switch ->
        %{
          to_plan: export_text(switch.to_plan),
          amount: switch.amount,
          currency: export_text(switch.currency),
          effective_at: export_time(switch.effective_at)
        }

      _none ->
        nil
    end
  end

  defp export_payment(%Payment{} = p) do
    %{
      paid_at: export_time(p.paid_at),
      amount: p.amount,
      currency: export_text(p.currency),
      plan: export_text(p.plan),
      method: export_text(p.method),
      state: export_text(p.state),
      covers_from: export_time(p.covers_from),
      covers_until: export_time(p.covers_until)
    }
  end

  defp export_text(nil), do: nil
  defp export_text(value), do: Atom.to_string(value)

  defp export_time(nil), do: nil

  defp export_time(%DateTime{} = at),
    do: at |> DateTime.truncate(:second) |> DateTime.to_iso8601()

  @doc """
  Ends the subscription of an account that is being deleted (FR-019, FR-020, R-10). Call it inside
  the deletion's transaction, before the `users` row goes: the live subscription becomes `ended`
  (reason `account_deleted`), a scheduled switch is `discarded`, an open grace is closed
  `deleted`, and the `CancelDeletedSubscription` job that cancels it at the company at once is
  inserted in the same transaction, so the deletion never waits on the company and the
  cancellation is never lost. No email is sent. Does nothing for an account without a live
  subscription.
  """
  @spec end_for_deleted_account!(Ecto.UUID.t()) :: :ok
  def end_for_deleted_account!(user_id) when is_binary(user_id) do
    now = Clock.utc_now()

    case lock_account_subscription(user_id) do
      {:ok, _user, %Subscription{id: id} = subscription} ->
        at = DateTime.truncate(now, :second)

        Repo.update_all(
          from(w in PlanSwitch, where: w.subscription_id == ^id and w.state == :scheduled),
          set: [state: :discarded, updated_at: at]
        )

        close_grace(locked_grace(subscription), :deleted, now)

        ended =
          subscription
          |> Ecto.Changeset.change(state: :ended, ended_at: at, ended_reason: :account_deleted)
          |> Repo.update!()

        {:ok, _event} =
          record_event(ended, :ended, "account_deleted", %{reason: :account_deleted})

        enqueue_deleted_cancel(ended)

      _no_live_subscription ->
        :ok
    end
  end

  defp enqueue_deleted_cancel(%Subscription{provider_subscription_ref: ref})
       when is_binary(ref) do
    Oban.insert!(
      CancelDeletedSubscription.new(%{"provider" => provider_name(), "subscription_ref" => ref})
    )

    :ok
  end

  defp enqueue_deleted_cancel(_subscription), do: :ok

  @doc """
  Payment issues, newest first (used by `mix billing.issues`). Options: `:since` (a `Date` or
  `DateTime`), `:kind` (an atom of `PaymentIssue.kinds/0`) and `:limit`.
  """
  @spec list_issues(keyword()) :: [PaymentIssue.t()]
  def list_issues(opts \\ []) do
    from(i in PaymentIssue, order_by: [desc: i.inserted_at, desc: i.id])
    |> issues_since(Keyword.get(opts, :since))
    |> issues_of_kind(Keyword.get(opts, :kind))
    |> issues_limit(Keyword.get(opts, :limit))
    |> Repo.all()
  end

  defp issues_since(query, nil), do: query

  defp issues_since(query, %Date{} = date),
    do: issues_since(query, DateTime.new!(date, ~T[00:00:00], "Etc/UTC"))

  defp issues_since(query, %DateTime{} = since),
    do: from(i in query, where: i.inserted_at >= ^since)

  defp issues_of_kind(query, nil), do: query
  defp issues_of_kind(query, kind), do: from(i in query, where: i.kind == ^kind)

  defp issues_limit(query, nil), do: query
  defp issues_limit(query, limit) when is_integer(limit), do: from(i in query, limit: ^limit)

  @doc false
  @spec provider_name() :: String.t()
  def provider_name,
    do: if(Provider.adapter() == Fretmonk.Billing.Stripe, do: "stripe", else: "simulated")

  @doc """
  Records a verified, reduced confirmation and queues its application (contracts/webhook.md § 1-2).
  The `(provider, event_id)` ledger row and the job are one transaction, so a repeat of the same
  event is `:duplicate` and queues nothing (FR-015). Never reads the sales state (FR-017).
  """
  @spec receive_event(map()) :: {:ok, :queued | :duplicate}
  def receive_event(%{"event_id" => event_id, "type" => type} = reduced) do
    {:ok, result} =
      Repo.transaction(fn ->
        row =
          Repo.insert!(
            PaymentEvent.changeset(%PaymentEvent{}, %{
              provider: provider_name(),
              event_id: event_id,
              type: type,
              received_at: Clock.utc_now()
            }),
            on_conflict: :nothing,
            conflict_target: [:provider, :event_id]
          )

        if is_nil(row.id) do
          :duplicate
        else
          Oban.insert!(ApplyEvent.new(reduced))
          :queued
        end
      end)

    {:ok, result}
  end

  @doc """
  Applies one reduced confirmation in one transaction (contracts/webhook.md § 3): the account is
  locked first, so concurrent or disordered deliveries of the same payments give one grant, one
  payment row and one email job each (SC-003). Order does not matter (R-06). Sales state is never
  read. Broadcasts go out after the commit. `:ok`, or raises so Oban retries.
  """
  @spec apply_event(map()) :: :ok
  def apply_event(%{"type" => type, "event_id" => event_id} = event) do
    {:ok, broadcasts} =
      Repo.transaction(fn ->
        broadcasts = apply_type(type, event)
        mark_processed(event_id)
        broadcasts
      end)

    for {user_id, message} <- broadcasts,
        do: Phoenix.PubSub.broadcast(Fretmonk.PubSub, topic(user_id), message)

    :ok
  end

  @doc """
  Voids an unpaid purchase at the company and marks it `voided`; never a paid one (R-09). `:ok`
  also for a purchase that is gone. The company's error is returned, so the job is retried.
  """
  @spec void_purchase(Ecto.UUID.t()) :: :ok | {:error, term()}
  def void_purchase(purchase_id) do
    case Repo.get(Purchase, purchase_id) do
      nil -> :ok
      %Purchase{state: :paid} -> :ok
      %Purchase{} = purchase -> do_void(purchase)
    end
  end

  defp do_void(purchase) do
    case Provider.adapter().void(purchase) do
      result when result == :ok or result == {:error, :no_reference} ->
        if Purchase.transition?(purchase.state, :voided) do
          purchase |> Purchase.transition_changeset(:voided) |> Repo.update!()
          broadcast_purchase(purchase)
        end

        :ok

      {:error, _reason} = error ->
        error
    end
  end

  defp broadcast_purchase(%Purchase{user_id: user_id, id: id}) when is_binary(user_id),
    do: Phoenix.PubSub.broadcast(Fretmonk.PubSub, topic(user_id), {:purchase_updated, id})

  defp broadcast_purchase(_purchase), do: :ok

  # -- owner actions of the Subscription screen (spec 071, contracts/billing-api.md) -----------

  @doc """
  Stops the renewal at the end of the paid period (FR-005). The account and subscription rows are
  locked, the company is asked while the lock is held and the row is written only when it
  answered `:ok` (R-01, R-06): `{:error, :provider_unavailable}` writes nothing and queues a read
  of the real state. A second press finds the cancellation in place and answers `{:ok, :already}`
  without a second call, event or email. A scheduled plan switch is discarded with it. Allowed
  whatever the sales state (FR-017); a cancellation during a grace ends Pro at the grace's end.
  """
  @spec cancel(Scope.t()) ::
          {:ok, %{ends_at: DateTime.t()}}
          | {:ok, :already}
          | {:error, :not_allowed | :provider_unavailable}
  def cancel(%Scope{user: %{id: user_id}}), do: owner_action(user_id, &do_cancel/1)
  def cancel(_scope), do: {:error, :not_allowed}

  @doc """
  Takes the cancellation back while Pro has not ended (FR-006): the renewal date is unchanged.
  `{:ok, :already}` when nothing is cancelled, `{:error, :not_allowed}` once the subscription has
  ended or its last Pro instant has passed. Same locking and company rules as `cancel/1`.
  """
  @spec undo_cancel(Scope.t()) ::
          {:ok, %{next_charge_at: DateTime.t()}}
          | {:ok, :already}
          | {:error, :not_allowed | :provider_unavailable}
  def undo_cancel(%Scope{user: %{id: user_id}}), do: owner_action(user_id, &do_undo_cancel/1)
  def undo_cancel(_scope), do: {:error, :not_allowed}

  # One owner action in one transaction. `fun` gets the locked subscription and answers
  # `{:ok, value, changed_subscription | nil}` or `{:error, reason, subscription | nil}`. Whatever
  # is not `:ok` rolls back, so a refused or unconfirmed company call leaves the rows as they were.
  defp owner_action(user_id, fun) do
    result =
      Repo.transaction(fn ->
        with {:ok, _user, subscription} <- lock_account_subscription(user_id),
             {:ok, value, changed} <- fun.(subscription) do
          {value, changed}
        else
          {:error, :provider_unavailable, %Subscription{id: id}} ->
            Repo.rollback({:provider_unavailable, id})

          {:error, reason, _subscription} ->
            Repo.rollback({reason, nil})

          {:error, _no_account_or_subscription} ->
            Repo.rollback({:not_allowed, nil})
        end
      end)

    case result do
      {:ok, {value, changed}} ->
        with %Subscription{} <- changed,
             do: broadcast_subscription_changed(changed.user_id, changed.id)

        {:ok, value}

      {:error, {:provider_unavailable, subscription_id}} ->
        # The company may have applied it: read its state later (R-09).
        Oban.insert(ReconcileSubscription.new(%{"subscription_id" => subscription_id}))
        {:error, :provider_unavailable}

      {:error, {reason, _}} ->
        {:error, reason}
    end
  end

  defp do_cancel(%Subscription{cancel_effective_at: %DateTime{}}), do: {:ok, :already, nil}

  defp do_cancel(%Subscription{provider_subscription_ref: ref} = subscription)
       when is_binary(ref) do
    with :ok <- release_schedule(subscription),
         :ok <- provider_ok(Provider.call(:cancel_at_period_end, [ref])) do
      now = Clock.utc_now()
      ends_at = cancel_ends_at(subscription)

      updated =
        subscription
        |> Ecto.Changeset.change(
          cancel_requested_at: DateTime.truncate(now, :second),
          cancel_effective_at: ends_at,
          provider_schedule_ref: nil
        )
        |> Repo.update!()

      discarded? = discard_scheduled_switch(updated, now)
      stop_grace_retries(updated, now)

      {:ok, _event} =
        record_event(updated, :cancelled, occurrence(updated, :cancelled), %{
          ends_at: ends_at,
          switch_discarded: discarded?
        })

      {:ok, %{ends_at: ends_at}, updated}
    else
      {:error, :provider_unavailable} -> {:error, :provider_unavailable, subscription}
    end
  end

  defp do_cancel(_subscription), do: {:error, :not_allowed, nil}

  defp do_undo_cancel(%Subscription{cancel_effective_at: nil}), do: {:ok, :already, nil}

  defp do_undo_cancel(%Subscription{provider_subscription_ref: ref} = subscription)
       when is_binary(ref) do
    now = Clock.utc_now()

    if DateTime.compare(subscription.cancel_effective_at, now) == :gt do
      case provider_ok(Provider.call(:resume, [ref])) do
        :ok ->
          updated =
            subscription
            |> Ecto.Changeset.change(cancel_requested_at: nil, cancel_effective_at: nil)
            |> Repo.update!()

          reopen_cancelled_grace(updated)

          next_charge_at = updated.current_period_end

          {:ok, _event} =
            record_event(
              updated,
              :cancellation_undone,
              occurrence(updated, :cancellation_undone),
              %{
                next_charge_at: next_charge_at
              }
            )

          {:ok, %{next_charge_at: next_charge_at}, updated}

        {:error, :provider_unavailable} ->
          {:error, :provider_unavailable, subscription}
      end
    else
      {:error, :not_allowed, nil}
    end
  end

  defp do_undo_cancel(_subscription), do: {:error, :not_allowed, nil}

  @doc """
  Starts the change of card on the company's page (FR-015). Nothing is written and no card data
  passes through the product: the owner is sent to `redirect_url`, and the result is applied from
  the company's confirmation (`apply_event/1`). `urls` are the product's own return addresses.
  `{:error, :not_allowed}` for Pix or a subscription that has ended; `{:error,
  :provider_unavailable}` when the company does not answer in time.
  """
  @spec start_card_change(Scope.t(), %{success_url: String.t(), cancel_url: String.t()}) ::
          {:ok, String.t()} | {:error, :not_allowed | :provider_unavailable}
  def start_card_change(%Scope{user: %{id: user_id}}, %{success_url: _, cancel_url: _} = urls) do
    case live_subscription(user_id) do
      %Subscription{provider_subscription_ref: ref} when is_binary(ref) ->
        case Provider.call(:start_card_change, [ref, Map.take(urls, [:success_url, :cancel_url])]) do
          {:ok, %{redirect_url: url}} when is_binary(url) -> {:ok, url}
          _unconfirmed -> {:error, :provider_unavailable}
        end

      _pix_ended_or_none ->
        {:error, :not_allowed}
    end
  end

  def start_card_change(_scope, _urls), do: {:error, :not_allowed}

  @doc """
  Where a card change stands, by the company's session reference (the owner's own rows only):
  `:changed` once the company's confirmation was applied, `:failed` once it said the session
  expired or was refused, `:pending` until either arrives.
  """
  @spec card_change_outcome(Scope.t(), term()) :: :changed | :failed | :pending
  def card_change_outcome(%Scope{user: %{id: user_id}}, session_ref)
      when is_binary(session_ref) do
    kinds =
      Repo.all(
        from e in SubscriptionEvent,
          where:
            e.user_id == ^user_id and e.dedupe_key == ^session_ref and
              e.kind in [:card_changed, :card_change_failed],
          select: e.kind
      )

    cond do
      :card_changed in kinds -> :changed
      :card_change_failed in kinds -> :failed
      true -> :pending
    end
  end

  def card_change_outcome(_scope, _session_ref), do: :pending

  @doc """
  What the owner is shown before scheduling a change of period (FR-012, FR-026): the other plan,
  its full price in the subscription's currency (read now from the configured prices) and the
  instant it starts, the end of the paid period. Nothing is written. `{:error, {:not_allowed,
  reason}}` for Pix or no subscription (`:no_card_subscription`), a cancelled subscription
  (`:cancelled`) and a grace (`:past_due`); `{:error, :price_unset}` when the price is not set.
  """
  @spec switch_summary(Scope.t()) ::
          {:ok,
           %{
             to_plan: :monthly | :yearly,
             amount: pos_integer(),
             currency: :usd | :brl,
             effective_at: DateTime.t()
           }}
          | {:error, {:not_allowed, :no_card_subscription | :cancelled | :past_due}}
          | {:error, :price_unset}
  def switch_summary(%Scope{user: %{id: user_id}}) do
    case live_subscription(user_id) do
      %Subscription{} = subscription -> summary_for_switch(subscription)
      nil -> {:error, {:not_allowed, :no_card_subscription}}
    end
  end

  def switch_summary(_scope), do: {:error, {:not_allowed, :no_card_subscription}}

  defp summary_for_switch(%Subscription{cancel_effective_at: %DateTime{}}),
    do: {:error, {:not_allowed, :cancelled}}

  defp summary_for_switch(%Subscription{state: :past_due}),
    do: {:error, {:not_allowed, :past_due}}

  defp summary_for_switch(%Subscription{state: :active} = subscription) do
    to_plan = other_plan(subscription.plan)

    case price(subscription.currency, to_plan) do
      {:ok, amount} ->
        {:ok,
         %{
           to_plan: to_plan,
           amount: amount,
           currency: subscription.currency,
           effective_at: subscription.current_period_end
         }}

      {:error, :price_unset} ->
        {:error, :price_unset}
    end
  end

  defp summary_for_switch(_subscription), do: {:error, {:not_allowed, :no_card_subscription}}

  defp other_plan(:monthly), do: :yearly
  defp other_plan(:yearly), do: :monthly

  @doc """
  Schedules the change of period at the end of the paid period (FR-012, FR-026), nothing charged
  today. `shown_amount` is the amount the owner saw: when the price has changed since, nothing is
  written and `{:error, {:price_changed, summary}}` carries the new summary to show again. The
  amount is captured on the switch and is the one that will be charged. A second press finds the
  switch in place (`{:ok, :already}`); a switch to another plan replaces the scheduled one. Same
  locking and company rules as `cancel/1`.
  """
  @spec confirm_switch(Scope.t(), integer() | String.t()) ::
          {:ok, PlanSwitch.t()}
          | {:ok, :already}
          | {:error,
             {:price_changed, map()} | :not_allowed | :price_unset | :provider_unavailable}
  def confirm_switch(%Scope{user: %{id: user_id}}, shown_amount),
    do: owner_action(user_id, &do_confirm_switch(&1, shown_amount))

  def confirm_switch(_scope, _shown_amount), do: {:error, :not_allowed}

  @doc """
  Takes a scheduled switch back while it has not applied (FR-013): the plan and price stay. The
  company drops its schedule first; `{:ok, :already}` when none is scheduled.
  """
  @spec undo_switch(Scope.t()) ::
          {:ok, :undone} | {:ok, :already} | {:error, :not_allowed | :provider_unavailable}
  def undo_switch(%Scope{user: %{id: user_id}}), do: owner_action(user_id, &do_undo_switch/1)
  def undo_switch(_scope), do: {:error, :not_allowed}

  defp do_confirm_switch(%Subscription{} = subscription, shown_amount) do
    case scheduled_switch(subscription) do
      %PlanSwitch{} ->
        {:ok, :already, nil}

      nil ->
        with {:ok, summary} <- switch_summary_of(subscription),
             :ok <- check_shown_amount(summary, shown_amount) do
          schedule_switch(subscription, summary)
        else
          {:error, reason} -> {:error, reason, nil}
        end
    end
  end

  defp switch_summary_of(%Subscription{provider_subscription_ref: ref} = subscription)
       when is_binary(ref) do
    case summary_for_switch(subscription) do
      {:ok, summary} -> {:ok, summary}
      {:error, {:not_allowed, _reason}} -> {:error, :not_allowed}
      {:error, :price_unset} -> {:error, :price_unset}
    end
  end

  defp switch_summary_of(_subscription), do: {:error, :not_allowed}

  # The owner confirms the amount they saw (FR-026): another amount now shows the summary again.
  defp check_shown_amount(%{amount: amount} = summary, shown) do
    if shown_amount(shown) == amount, do: :ok, else: {:error, {:price_changed, summary}}
  end

  defp shown_amount(amount) when is_integer(amount), do: amount

  defp shown_amount(amount) when is_binary(amount) do
    case Integer.parse(amount) do
      {cents, ""} -> cents
      _ -> nil
    end
  end

  defp shown_amount(_amount), do: nil

  defp schedule_switch(subscription, summary) do
    ref = subscription.provider_subscription_ref

    terms = %{
      plan: summary.to_plan,
      currency: summary.currency,
      amount: summary.amount,
      effective_at: summary.effective_at
    }

    with {:ok, %{schedule_ref: schedule_ref}} <- Provider.call(:schedule_switch, [ref, terms]) do
      switch =
        %PlanSwitch{subscription_id: subscription.id}
        |> PlanSwitch.changeset(%{
          from_plan: subscription.plan,
          to_plan: summary.to_plan,
          currency: summary.currency,
          amount: summary.amount,
          effective_at: summary.effective_at,
          state: :scheduled
        })
        |> Repo.insert!()

      updated =
        subscription
        |> Ecto.Changeset.change(provider_schedule_ref: schedule_ref)
        |> Repo.update!()

      {:ok, _event} =
        record_event(updated, :switch_scheduled, occurrence(updated, :switch_scheduled), %{
          from_plan: switch.from_plan,
          to_plan: switch.to_plan,
          amount: switch.amount,
          currency: switch.currency,
          effective_at: switch.effective_at
        })

      {:ok, switch, updated}
    else
      _unconfirmed -> {:error, :provider_unavailable, subscription}
    end
  end

  defp do_undo_switch(%Subscription{} = subscription) do
    case scheduled_switch(subscription) do
      nil ->
        {:ok, :already, nil}

      %PlanSwitch{} = switch ->
        with :ok <- release_schedule(subscription) do
          now = DateTime.truncate(Clock.utc_now(), :second)
          switch |> Ecto.Changeset.change(state: :undone, updated_at: now) |> Repo.update!()

          updated =
            subscription |> Ecto.Changeset.change(provider_schedule_ref: nil) |> Repo.update!()

          {:ok, _event} =
            record_event(updated, :switch_undone, occurrence(updated, :switch_undone), %{
              plan: updated.plan
            })

          {:ok, :undone, updated}
        else
          {:error, :provider_unavailable} -> {:error, :provider_unavailable, subscription}
        end
    end
  end

  # Which time this kind of event happens for the subscription (cancel, undo, cancel again are
  # three events). Read under the subscription's row lock, so two presses never get the same one.
  defp occurrence(%Subscription{id: id}, kind) do
    count =
      Repo.aggregate(
        from(e in SubscriptionEvent, where: e.subscription_id == ^id and e.kind == ^kind),
        :count
      )

    "n#{count + 1}"
  end

  defp provider_ok(:ok), do: :ok
  defp provider_ok(_error), do: {:error, :provider_unavailable}

  # Cancelling during a grace stops the retries (FR-008): the grace closes as `cancelled`, Pro runs
  # to its end, and `expire_renewal_graces/1` ends the subscription then.
  defp stop_grace_retries(%Subscription{state: :past_due, id: id}, now) do
    Repo.update_all(
      from(g in RenewalGrace, where: g.subscription_id == ^id and is_nil(g.outcome)),
      set: [outcome: :cancelled, closed_at: DateTime.truncate(now, :second)]
    )
  end

  defp stop_grace_retries(_subscription, _now), do: :ok

  # Taking the cancellation back while the grace still runs gives the grace back.
  defp reopen_cancelled_grace(%Subscription{state: :past_due, id: id}) do
    now = Clock.utc_now()

    Repo.update_all(
      from(g in RenewalGrace,
        where: g.subscription_id == ^id and g.outcome == :cancelled and g.grace_ends_at > ^now
      ),
      set: [outcome: nil, closed_at: nil]
    )
  end

  defp reopen_cancelled_grace(_subscription), do: :ok

  # The last Pro instant: the period end, or the end of the open grace when one is running.
  defp cancel_ends_at(%Subscription{state: :past_due, id: id, current_period_end: period_end}) do
    Repo.one(
      from g in RenewalGrace,
        where: g.subscription_id == ^id and is_nil(g.outcome),
        select: g.grace_ends_at
    ) || period_end
  end

  defp cancel_ends_at(%Subscription{current_period_end: period_end}), do: period_end

  # A scheduled switch cannot happen once the subscription ends: the company drops its schedule.
  defp release_schedule(%Subscription{
         provider_schedule_ref: schedule,
         provider_subscription_ref: ref
       })
       when is_binary(schedule),
       do: provider_ok(Provider.call(:unschedule_switch, [ref, schedule]))

  defp release_schedule(_subscription), do: :ok

  defp discard_scheduled_switch(%Subscription{id: id} = subscription, now) do
    {count, _} =
      Repo.update_all(
        from(w in PlanSwitch, where: w.subscription_id == ^id and w.state == :scheduled),
        set: [state: :discarded, updated_at: DateTime.truncate(now, :second)]
      )

    if count > 0 do
      {:ok, _event} =
        record_event(subscription, :switch_discarded, occurrence(subscription, :switch_discarded))

      true
    else
      false
    end
  end

  # -- shared by the subscription actions and events (spec 071) ---------------------------------

  @live_states [:active, :past_due]

  @doc false
  # Locks the account row, then the account's subscription row `FOR UPDATE` (the order of
  # `apply_event/1`, so an owner action and a company event wait for each other instead of
  # crossing), and re-checks the state: the subscription must be in one of `states` (by default
  # `:active` or `:past_due`). Call it inside `Repo.transaction/1`. A second press that finds the
  # state already changed gets `{:error, :not_allowed}` and can answer "already done" (R-06).
  @spec lock_account_subscription(Ecto.UUID.t(), [Subscription.state()]) ::
          {:ok, User.t(), Subscription.t()} | {:error, :no_account | :not_allowed}
  def lock_account_subscription(user_id, states \\ @live_states) when is_list(states) do
    case lock_account(user_id) do
      nil ->
        {:error, :no_account}

      %User{} = user ->
        subscription =
          Repo.one(
            from s in Subscription,
              where: s.user_id == ^user_id and s.state in ^states,
              order_by: [desc: s.inserted_at],
              limit: 1,
              lock: "FOR UPDATE"
          )

        if subscription, do: {:ok, user, subscription}, else: {:error, :not_allowed}
    end
  end

  @doc false
  # Tells the owner's open screens, after the commit, that the subscription changed
  # (`{:subscription_changed, subscription_id}` on the account topic). Two tabs agree (US2-6).
  @spec broadcast_subscription_changed(Ecto.UUID.t() | nil, Ecto.UUID.t()) :: :ok
  def broadcast_subscription_changed(user_id, subscription_id) when is_binary(user_id),
    do:
      Phoenix.PubSub.broadcast(
        Fretmonk.PubSub,
        topic(user_id),
        {:subscription_changed, subscription_id}
      )

  def broadcast_subscription_changed(_user_id, _subscription_id), do: :ok

  @doc false
  # Records what happened to `subscription` exactly once: the unique `(subscription_id, kind,
  # dedupe_key)` makes a repeated press or a repeated company event add nothing (FR-018). A new row
  # of a kind that has an email also enqueues its job, unique per event, in the same transaction
  # (R-06); `:already` enqueues nothing. `dedupe_key` is the instant or company reference that
  # tells one occurrence from another; `data` holds plain values only (never card data).
  @spec record_event(Subscription.t(), SubscriptionEvent.kind(), String.t() | DateTime.t(), map()) ::
          {:ok, SubscriptionEvent.t()} | :already
  def record_event(%Subscription{} = subscription, kind, dedupe_key, data \\ %{})
      when is_atom(kind) and is_map(data) do
    attrs = %{
      subscription_id: subscription.id,
      user_id: subscription.user_id,
      kind: kind,
      dedupe_key: dedupe_key(dedupe_key),
      data: plain(data)
    }

    case SubscriptionEvent.insert_once(attrs) do
      {:ok, event} ->
        if SubscriptionEmail.emails?(kind),
          do: Oban.insert!(DeliverSubscriptionEmail.new(%{"event_id" => event.id}))

        {:ok, event}

      :already ->
        :already

      {:error, changeset} ->
        raise Ecto.InvalidChangesetError, action: :insert, changeset: changeset
    end
  end

  @doc false
  # Writes what the company really holds into the subscription row (R-09, FR-023, FR-030): the
  # cancel flag and its date, the state, the period end, the scheduled switch and the card's short
  # form. `remote` is the answer of `fetch_subscription/1`. When anything differed the row is
  # corrected, one `mismatch` issue records which subscription drifted (ids only, no payload), and
  # the owner's screens are told after the commit. `{:corrected, subscription}` or `:same`.
  @spec correct_drift(Ecto.UUID.t(), Provider.subscription_state(), map() | nil) ::
          {:corrected, Subscription.t()} | :same | :gone
  def correct_drift(subscription_id, remote, seen \\ nil) when is_binary(subscription_id) do
    {:ok, result} = Repo.transaction(fn -> do_correct_drift(subscription_id, remote, seen) end)

    with {:corrected, %Subscription{} = updated} <- result,
         do: broadcast_subscription_changed(updated.user_id, updated.id)

    result
  end

  # The body of `correct_drift/3`, for a caller that already holds a transaction and tells the
  # owner's screens itself after its commit. `seen` is what the caller read of the row before it
  # asked the company: when the row moved since (an owner action or a confirmation landed while the
  # company was being read), that answer is stale and nothing is written; the next read decides.
  defp do_correct_drift(subscription_id, remote, seen \\ nil) do
    with %Subscription{user_id: user_id} when is_binary(user_id) <-
           Repo.get(Subscription, subscription_id),
         %User{} <- lock_account(user_id),
         %Subscription{} = subscription <-
           Repo.one(from s in Subscription, where: s.id == ^subscription_id, lock: "FOR UPDATE") do
      changes = if stale?(subscription, seen), do: %{}, else: drift(subscription, remote)

      if changes == %{} do
        :same
      else
        updated = subscription |> Ecto.Changeset.change(changes) |> Repo.update!()
        close_dropped_switch(updated, changes)
        issue(:mismatch, user_id, subscription.provider_subscription_ref, nil, nil)
        {:corrected, updated}
      end
    else
      _no_subscription -> :gone
    end
  end

  defp drift_fields(%Subscription{} = subscription),
    do:
      Map.take(subscription, [
        :state,
        :cancel_effective_at,
        :current_period_end,
        :provider_schedule_ref,
        :card_brand,
        :card_last4
      ])

  defp stale?(_subscription, nil), do: false
  defp stale?(subscription, seen), do: drift_fields(subscription) != seen

  defp drift(%Subscription{state: :incomplete}, _remote), do: %{}

  defp drift(%Subscription{} = subscription, remote) do
    now = DateTime.truncate(Clock.utc_now(), :second)

    %{}
    |> drift_state(subscription, remote, now)
    |> drift_cancel(subscription, remote, now)
    |> drift_field(:current_period_end, subscription, remote.current_period_end)
    |> drift_field(:provider_schedule_ref, subscription, remote.schedule_ref)
    |> drift_card(subscription, remote)
  end

  # The company ended it; a deleted or cancelled subscription is not brought back by a read.
  defp drift_state(changes, %Subscription{state: :ended}, _remote, _now), do: changes

  defp drift_state(changes, subscription, %{status: status}, now) do
    case {subscription.state, status} do
      {_state, status} when status in ["canceled", "incomplete_expired"] ->
        reason =
          if subscription.cancel_effective_at, do: :cancelled, else: subscription.ended_reason

        Map.merge(changes, %{state: :ended, ended_at: now, ended_reason: reason})

      {:active, status} when status in ["past_due", "unpaid"] ->
        Map.put(changes, :state, :past_due)

      {:past_due, "active"} ->
        Map.put(changes, :state, :active)

      _same ->
        changes
    end
  end

  defp drift_cancel(changes, %Subscription{state: :ended}, _remote, _now), do: changes

  defp drift_cancel(changes, subscription, %{cancel_at_period_end: true} = remote, now) do
    if is_nil(subscription.cancel_effective_at),
      do:
        Map.merge(changes, %{
          cancel_requested_at: now,
          cancel_effective_at: remote.current_period_end
        }),
      else: changes
  end

  defp drift_cancel(changes, subscription, %{cancel_at_period_end: false}, _now) do
    if subscription.cancel_effective_at,
      do: Map.merge(changes, %{cancel_requested_at: nil, cancel_effective_at: nil}),
      else: changes
  end

  defp drift_field(changes, field, subscription, value) do
    if Map.get(subscription, field) != value and
         not (is_nil(value) and field == :current_period_end),
       do: Map.put(changes, field, value),
       else: changes
  end

  # Only a card the company names replaces the stored one: no card there says nothing of ours.
  defp drift_card(changes, subscription, %{card_brand: brand, card_last4: last4})
       when is_binary(brand) and is_binary(last4) do
    if {subscription.card_brand, subscription.card_last4} == {brand, last4},
      do: changes,
      else: Map.merge(changes, %{card_brand: brand, card_last4: last4})
  end

  defp drift_card(changes, _subscription, _remote), do: changes

  # The company holds no schedule any more: the scheduled switch cannot happen.
  defp close_dropped_switch(subscription, %{provider_schedule_ref: nil}) do
    Repo.update_all(
      from(w in PlanSwitch,
        where: w.subscription_id == ^subscription.id and w.state == :scheduled
      ),
      set: [state: :undone, updated_at: DateTime.truncate(Clock.utc_now(), :second)]
    )
  end

  defp close_dropped_switch(_subscription, _changes), do: :ok

  defp dedupe_key(%DateTime{} = at), do: DateTime.to_iso8601(at)
  defp dedupe_key(key) when is_binary(key), do: key

  # Dates go into an event as ISO 8601 text, so the stored map is what a job reads back.
  defp plain(data) do
    Map.new(data, fn
      {key, %DateTime{} = at} ->
        {to_string(key), DateTime.to_iso8601(at)}

      {key, value} when is_atom(value) and not is_boolean(value) and not is_nil(value) ->
        {to_string(key), Atom.to_string(value)}

      {key, value} ->
        {to_string(key), value}
    end)
  end

  # -- apply ----------------------------------------------------------------------------------

  # A setup-mode session is a card change, not a purchase (spec 071): it has no purchase to find.
  # The company's confirmation is what changes the card, even if the owner never comes back
  # (FR-015); only the brand and the last four digits it answers are kept (FR-016).
  defp apply_type("checkout.session.completed", %{"mode" => "setup"} = event) do
    with_setup_subscription(event, fn subscription ->
      attach_card(subscription, event)
    end)
  end

  defp apply_type("checkout.session.expired", %{"mode" => "setup"} = event) do
    with_setup_subscription(event, fn subscription ->
      case record_event(subscription, :card_change_failed, event["object_id"] || "none") do
        {:ok, _event} -> [{subscription.user_id, {:subscription_changed, subscription.id}}]
        :already -> []
      end
    end)
  end

  defp apply_type("checkout.session.completed", event) do
    with_purchase(event, fn purchase ->
      case event["subscription"] do
        ref when is_binary(ref) and is_nil(purchase.provider_subscription_ref) ->
          purchase |> Purchase.subscription_ref_changeset(ref) |> Repo.update!()

        _ ->
          :ok
      end

      []
    end)
  end

  defp apply_type("checkout.session.expired", event), do: settle(event, :expired)
  defp apply_type("payment_intent.payment_failed", event), do: settle(event, :refused)
  defp apply_type("payment_intent.canceled", event), do: settle(event, :cancelled)

  defp apply_type("invoice.paid", event) do
    with_account(event, fn purchase, user -> apply_invoice(event, purchase, user) end)
  end

  defp apply_type("payment_intent.succeeded", event) do
    if "pix" in List.wrap(event["methods"]) do
      with_account(event, fn purchase, user -> apply_pix(event, purchase, user) end)
    else
      # A card-only intent made by Checkout: its `invoice.paid` is the one that counts.
      []
    end
  end

  # A renewal the company could not charge opens the grace (FR-008); see `register_failure/3`.
  defp apply_type("invoice.payment_failed", event) do
    with %Subscription{id: id, user_id: user_id} when is_binary(user_id) <-
           subscription_by_ref(event["subscription"]),
         %DateTime{} = due_at <- from_unix(event["due_at"]),
         %User{} <- lock_account(user_id) do
      subscription = Repo.one!(from s in Subscription, where: s.id == ^id, lock: "FOR UPDATE")

      if renewal_pending?(subscription, due_at, event) and
           register_failure(subscription, due_at, event),
         do: [{user_id, {:subscription_changed, id}}],
         else: []
    else
      _unknown_or_malformed -> []
    end
  end

  defp apply_type("customer.subscription.deleted", event) do
    case subscription_by_ref(event["object_id"]) do
      %Subscription{state: state} = subscription when state != :ended ->
        user_id = subscription.user_id
        lock_account(user_id)

        ended =
          Repo.one!(from s in Subscription, where: s.id == ^subscription.id, lock: "FOR UPDATE")

        end_subscription(ended)
        [{user_id, {:subscription_changed, ended.id}}]

      _ended_or_unknown ->
        []
    end
  end

  # The company's own view of a change it made (R-09): only a difference with the row is written.
  defp apply_type("customer.subscription.updated", event) do
    with %Subscription{id: id, user_id: user_id} when is_binary(user_id) <-
           subscription_by_ref(event["object_id"]),
         {:corrected, _subscription} <- do_correct_drift(id, remote_from_event(event)) do
      [{user_id, {:subscription_changed, id}}]
    else
      _same_or_unknown -> []
    end
  end

  defp apply_type("charge.refunded", event), do: money_issue(:refund, event, :refunded)
  defp apply_type("charge.dispute.created", event), do: money_issue(:chargeback, event, :disputed)
  defp apply_type(_type, _event), do: []

  # The live subscription a card-change session belongs to, with the account and the row locked.
  # An ended subscription has no card to change; an unknown one is ignored.
  defp with_setup_subscription(event, fun) do
    with %Subscription{id: id, user_id: user_id} when is_binary(user_id) <-
           subscription_by_ref(event["subscription"]),
         %User{} <- lock_account(user_id),
         %Subscription{state: state} = subscription when state in @live_states <-
           Repo.one!(from s in Subscription, where: s.id == ^id, lock: "FOR UPDATE") do
      fun.(subscription)
    else
      _ended_or_unknown -> []
    end
  end

  # The company's answer for the new card is read with the session's setup reference. It is
  # written with the event that says so: the same confirmation twice changes and tells once
  # (SC-008). A company that cannot be reached raises, so the job is retried.
  defp attach_card(%Subscription{provider_subscription_ref: ref} = subscription, event) do
    with setup when is_binary(setup) <- event["setup_ref"],
         false <- card_change_recorded?(subscription, event["object_id"]),
         {:ok, %{brand: brand, last4: last4}} <- Provider.call(:attach_card, [ref, setup]) do
      updated =
        subscription
        |> Ecto.Changeset.change(card_brand: brand, card_last4: last4)
        |> Repo.update!()

      case record_event(updated, :card_changed, event["object_id"] || "none", %{
             card_brand: brand,
             card_last4: last4
           }) do
        {:ok, _event} ->
          retry_open_invoice(updated)
          [{updated.user_id, {:subscription_changed, updated.id}}]

        :already ->
          []
      end
    else
      nil -> []
      true -> []
      _unconfirmed -> raise "card change not confirmed by the company"
    end
  end

  defp card_change_recorded?(%Subscription{id: id}, session_ref) do
    Repo.exists?(
      from e in SubscriptionEvent,
        where:
          e.subscription_id == ^id and e.kind == :card_changed and
            e.dedupe_key == ^(session_ref || "none")
    )
  end

  # During a grace the new card is tried at once (FR-015); the company's own retries go on when
  # this one fails, so its answer does not undo the card change.
  defp retry_open_invoice(%Subscription{state: :past_due, provider_subscription_ref: ref}),
    do: Provider.call(:retry_open_invoice, [ref])

  defp retry_open_invoice(_subscription), do: :ok

  # The company ended the subscription. The reason stays the one already set (`renewal_failed`,
  # `account_deleted`, `duplicate`); otherwise it is a cancellation. Pro itself runs to
  # `paid_until` and ends in `end_paid_periods/1`.
  defp end_subscription(%Subscription{state: :ended}), do: :ok

  defp end_subscription(%Subscription{} = subscription) do
    subscription
    |> Ecto.Changeset.change(
      state: :ended,
      ended_at: DateTime.truncate(Clock.utc_now(), :second),
      ended_reason: subscription.ended_reason || :cancelled
    )
    |> Repo.update!()
  end

  defp remote_from_event(event) do
    %{
      status: event["status"],
      cancel_at_period_end: event["cancel_at_period_end"] == true,
      current_period_end: from_unix(event["current_period_end"]),
      schedule_ref: event["schedule_ref"],
      card_brand: nil,
      card_last4: nil
    }
  end

  defp mark_processed(event_id) do
    Repo.update_all(
      from(e in PaymentEvent, where: e.provider == ^provider_name() and e.event_id == ^event_id),
      set: [processed_at: Clock.utc_now()]
    )
  end

  # The purchase the event names, or the unknown-account issue when there is none (US4-3).
  defp with_purchase(event, fun) do
    case resolve_purchase(event) do
      %Purchase{} = purchase -> fun.(purchase)
      nil -> unknown_account(event)
    end
  end

  # Locks the owner's account row first (one serialization point per account, also before the
  # entitlement row exists), then the purchase, and runs `fun` with both.
  defp with_account(event, fun) do
    with %Purchase{user_id: user_id} = found when is_binary(user_id) <- resolve_purchase(event),
         %User{} = user <- lock_account(user_id) do
      purchase = Repo.one!(from p in Purchase, where: p.id == ^found.id, lock: "FOR UPDATE")
      fun.(purchase, user)
    else
      _no_account -> unknown_account(event)
    end
  end

  defp unknown_account(event) do
    issue(:unknown_account, nil, event["object_id"], event["amount"], event["currency"])
    []
  end

  defp resolve_purchase(event) do
    by_id =
      with id when is_binary(id) <- event["purchase_id"],
           {:ok, id} <- Ecto.UUID.cast(id) do
        Repo.get(Purchase, id)
      else
        _ -> nil
      end

    by_id ||
      with ref when is_binary(ref) <- event["subscription"],
           %Subscription{purchase_id: purchase_id} <- subscription_by_ref(ref) do
        Repo.get(Purchase, purchase_id)
      else
        _ -> nil
      end
  end

  defp lock_account(user_id),
    do: Repo.one(from u in User, where: u.id == ^user_id, lock: "FOR UPDATE")

  defp lock_entitlement(user_id),
    do: Repo.one(from e in ProEntitlement, where: e.user_id == ^user_id, lock: "FOR UPDATE")

  defp subscription_by_ref(ref) when is_binary(ref),
    do: Repo.get_by(Subscription, provider_subscription_ref: ref)

  defp subscription_by_ref(_ref), do: nil

  defp payment_exists?(provider, ref),
    do: Repo.exists?(from p in Payment, where: p.provider == ^provider and p.provider_ref == ^ref)

  # State-only events: the purchase moves if the move is allowed, else nothing (a voided
  # purchase stays voided when the company reports its own cancellation).
  defp settle(event, state) do
    with_purchase(event, fn purchase ->
      if Purchase.transition?(purchase.state, state) do
        purchase |> Purchase.transition_changeset(state) |> Repo.update!()
        owner_broadcast(purchase, [])
      else
        []
      end
    end)
  end

  defp apply_invoice(event, purchase, user) do
    provider = purchase.provider
    ref = event["object_id"]
    subscription = subscription_by_ref(event["subscription"])
    {amount, currency} = expected(subscription, event, purchase)

    cond do
      not is_binary(ref) or not is_binary(event["subscription"]) ->
        issue(:mismatch, user.id, ref, event["amount"], event["currency"])
        []

      payment_exists?(provider, ref) ->
        []

      event["amount"] != amount or currency_atom(event["currency"]) != currency ->
        issue(:mismatch, user.id, ref, event["amount"], event["currency"])
        []

      true ->
        pay_card(event, purchase, user, subscription)
    end
  end

  defp expected(nil, _event, purchase), do: {purchase.amount, purchase.currency}

  # The renewal a scheduled switch starts is charged the amount captured at confirmation (FR-026).
  defp expected(subscription, event, _purchase) do
    case switch_for_period(subscription, event) do
      %PlanSwitch{amount: amount, currency: currency} -> {amount, currency}
      nil -> {subscription.amount, subscription.currency}
    end
  end

  # The scheduled switch whose `effective_at` is the start of the period this invoice pays.
  defp switch_for_period(%Subscription{id: id}, event) do
    with %DateTime{} = period_start <- from_unix(event["period_start"]) do
      Repo.one(
        from s in PlanSwitch,
          where:
            s.subscription_id == ^id and s.state == :scheduled and s.effective_at == ^period_start
      )
    end
  end

  defp pay_card(event, purchase, user, subscription) do
    entitlement = lock_entitlement(user.id)
    now = Clock.utc_now()
    paid_at = from_unix(event["paid_at"]) || now
    first? = is_nil(subscription)
    duplicate? = first? and live_subscription?(user.id)

    {covers_from, covers_until} =
      card_coverage(event, purchase, entitlement, paid_at, first?, duplicate?)

    # A payment for a renewal confirmed after the grace ended is honored once and leaves the
    # subscription ended (FR-011): it pays one period, it does not resume renewal.
    late? = not first? and not duplicate? and subscription.state == :ended

    subscription =
      cond do
        duplicate? -> nil
        first? -> insert_subscription(purchase, user, event, covers_until)
        late? -> subscription
        true -> renew_subscription(subscription, covers_until, event)
      end

    payment =
      insert_payment(purchase, user, subscription, %{
        provider: purchase.provider,
        provider_ref: event["object_id"],
        method: :card,
        amount: event["amount"],
        currency: currency_atom(event["currency"]),
        plan: (subscription && subscription.plan) || purchase.plan,
        card_brand: event["card_brand"],
        card_last4: event["card_last4"],
        paid_at: paid_at,
        covers_from: covers_from,
        covers_until: covers_until
      })

    if subscription && not first? && not late?, do: fix_grace(subscription, covers_from, now)

    put_entitlement(entitlement, user.id, covers_until, :card, %{})
    voided? = first? and purchase.state == :voided
    pay_purchase(purchase, event)

    if duplicate? do
      issue(:duplicate_paid, user.id, event["object_id"], event["amount"], event["currency"])

      Oban.insert!(
        CancelDuplicateSubscription.new(%{"subscription_ref" => event["subscription"]})
      )
    else
      if voided?,
        do:
          issue(:duplicate_paid, user.id, event["object_id"], event["amount"], event["currency"])
    end

    broadcasts = finish_payment(user, purchase, payment)

    # The screen shows the grace and the period: a renewal changes both.
    if subscription,
      do: broadcasts ++ [{user.id, {:subscription_changed, subscription.id}}],
      else: broadcasts
  end

  defp card_coverage(event, purchase, entitlement, paid_at, first?, duplicate?) do
    cond do
      duplicate? ->
        from = later(paid_at, entitlement && entitlement.paid_until)
        {from, Period.add(from, purchase.plan)}

      first? and purchase.starts_at ->
        {purchase.starts_at, Period.add(purchase.starts_at, purchase.plan)}

      true ->
        from = from_unix(event["period_start"]) || paid_at
        {from, from_unix(event["period_end"]) || Period.add(from, purchase.plan)}
    end
  end

  defp insert_subscription(purchase, user, event, covers_until) do
    %Subscription{
      user_id: user.id,
      purchase_id: purchase.id,
      card_brand: event["card_brand"],
      card_last4: event["card_last4"]
    }
    |> Subscription.changeset(%{
      plan: purchase.plan,
      currency: purchase.currency,
      amount: purchase.amount,
      provider_subscription_ref: event["subscription"],
      state: :active,
      current_period_end: covers_until
    })
    |> Repo.insert!()
  end

  # A renewal that arrives while the subscription is `past_due` ends the grace: it is active again.
  # One that was cancelled during the grace keeps the cancellation, now effective at the end of the
  # period just paid (FR-011, "Pro until DATE — does not renew").
  defp renew_subscription(subscription, covers_until, event) do
    period_end = later(subscription.current_period_end, covers_until)

    changes =
      [state: :active, current_period_end: period_end] ++
        if(subscription.state == :past_due and subscription.cancel_effective_at,
          do: [cancel_effective_at: period_end],
          else: []
        ) ++ card_changes(event)

    subscription
    |> Ecto.Changeset.change(changes)
    |> Repo.update!()
    |> apply_switch(event)
  end

  # The renewal a scheduled switch was waiting for has been paid: the new plan and the amount
  # captured at confirmation become the subscription's own (FR-012).
  defp apply_switch(%Subscription{} = subscription, event) do
    case switch_for_period(subscription, event) do
      %PlanSwitch{} = switch ->
        switch
        |> Ecto.Changeset.change(
          state: :applied,
          updated_at: DateTime.truncate(Clock.utc_now(), :second)
        )
        |> Repo.update!()

        subscription
        |> Ecto.Changeset.change(
          plan: switch.to_plan,
          amount: switch.amount,
          currency: switch.currency,
          provider_schedule_ref: nil
        )
        |> Repo.update!()

      nil ->
        subscription
    end
  end

  defp card_changes(%{"card_brand" => brand, "card_last4" => last4})
       when is_binary(brand) and is_binary(last4),
       do: [card_brand: brand, card_last4: last4]

  defp card_changes(_event), do: []

  # -- renewal grace (spec 071, FR-008..FR-011, R-05) ---------------------------------------------

  # A failure counts when the renewal is still to be paid: the subscription is live and not
  # cancelled, and the period it would start has not been paid already (events in any order).
  defp renewal_pending?(%Subscription{state: state} = subscription, due_at, event)
       when state in @live_states do
    open? = is_nil(subscription.cancel_effective_at) or state == :past_due
    unpaid? = DateTime.compare(subscription.current_period_end, due_at) != :gt
    open? and unpaid? and event["billing_reason"] != "subscription_create"
  end

  defp renewal_pending?(_subscription, _due_at, _event), do: false

  # First failure of a due instant: the grace opens, Pro is paid to its end, the owner is told
  # once. Later failures of the same renewal only count. `false` when nothing changed.
  defp register_failure(%Subscription{id: id} = subscription, due_at, event) do
    attempt = if is_integer(event["attempt"]), do: max(event["attempt"], 1), else: 1

    case Repo.one(
           from g in RenewalGrace,
             where: g.subscription_id == ^id and g.due_at == ^due_at,
             lock: "FOR UPDATE"
         ) do
      nil ->
        grace_ends_at = DateTime.add(due_at, Entitlements.renewal_grace_days(), :day)

        %RenewalGrace{subscription_id: id}
        |> RenewalGrace.changeset(%{
          due_at: due_at,
          grace_ends_at: grace_ends_at,
          attempts: attempt,
          provider_invoice_ref: event["object_id"]
        })
        |> Repo.insert!()

        subscription |> Ecto.Changeset.change(state: :past_due) |> Repo.update!()
        extend_paid_until(subscription.user_id, grace_ends_at)

        {:ok, _event} =
          record_event(subscription, :renewal_failed, due_at, %{
            due_at: due_at,
            grace_ends_at: grace_ends_at
          })

        true

      %RenewalGrace{outcome: nil, attempts: attempts} = grace when attempt > attempts ->
        grace |> Ecto.Changeset.change(attempts: attempt) |> Repo.update!()
        false

      _closed_or_repeated ->
        false
    end
  end

  defp extend_paid_until(user_id, until) do
    case lock_entitlement(user_id) do
      %ProEntitlement{} = entitlement ->
        entitlement
        |> Ecto.Changeset.change(paid_until: later(entitlement.paid_until, until))
        |> Repo.update!()

      nil ->
        :ok
    end
  end

  # The renewal was paid, by a retry or after a new card: each open grace it covers is `fixed`.
  defp fix_grace(%Subscription{id: id} = subscription, covers_from, now) do
    graces =
      Repo.all(
        from g in RenewalGrace,
          where: g.subscription_id == ^id and is_nil(g.outcome) and g.due_at <= ^covers_from,
          lock: "FOR UPDATE"
      )

    for grace <- graces do
      grace
      |> Ecto.Changeset.change(outcome: :fixed, closed_at: DateTime.truncate(now, :second))
      |> Repo.update!()

      record_event(subscription, :renewal_fixed, grace.due_at, %{due_at: grace.due_at})
    end

    :ok
  end

  @doc """
  Ends what the grace sweep finds due (FR-008, FR-011) and returns how many it ended: each open
  grace whose end has passed (subscription `ended`, reason `renewal_failed`, the company told to
  cancel, `renewal_not_fixed` recorded once with its email), and each subscription cancelled during
  a grace whose last Pro instant has passed (reason `cancelled`). Each is locked and re-checked, so
  a payment applied meanwhile wins and a second run changes nothing. Pro itself ends in
  `end_paid_periods/1` at the same instant, and only while sales are open (R-13).
  """
  @spec expire_renewal_graces(DateTime.t()) :: non_neg_integer()
  def expire_renewal_graces(now \\ Clock.utc_now()) do
    expired =
      Repo.all(
        from g in RenewalGrace,
          where: is_nil(g.outcome) and g.grace_ends_at <= ^now,
          select: g.subscription_id
      )

    cancelled =
      Repo.all(
        from s in Subscription,
          where:
            s.state == :past_due and not is_nil(s.cancel_effective_at) and
              s.cancel_effective_at <= ^now,
          select: s.id
      )

    Enum.count(expired, &end_grace(&1, :renewal_failed, now)) +
      Enum.count(cancelled -- expired, &end_grace(&1, :cancelled, now))
  end

  defp end_grace(subscription_id, reason, now) do
    {:ok, result} =
      Repo.transaction(fn ->
        with %Subscription{user_id: user_id} when is_binary(user_id) <-
               Repo.get(Subscription, subscription_id),
             %User{} <- lock_account(user_id),
             %Subscription{state: :past_due} = subscription <-
               Repo.one(
                 from s in Subscription, where: s.id == ^subscription_id, lock: "FOR UPDATE"
               ),
             {:ok, ended_at} <- grace_end_instant(subscription, reason, now) do
          grace = locked_grace(subscription)
          close_grace(grace, if(reason == :renewal_failed, do: :expired, else: :cancelled), now)

          ended =
            subscription
            |> Ecto.Changeset.change(state: :ended, ended_at: ended_at, ended_reason: reason)
            |> Repo.update!()

          note_pro_ended(user_id, reason)
          enqueue_company_cancel(ended)

          record_end(ended, reason, grace, ended_at)

          {user_id, {:subscription_changed, ended.id}}
        else
          _already_handled -> nil
        end
      end)

    with {user_id, message} <- result,
         do: Phoenix.PubSub.broadcast(Fretmonk.PubSub, topic(user_id), message)

    result != nil
  end

  defp record_end(ended, :renewal_failed, grace, ended_at) do
    due_at = if grace, do: grace.due_at, else: ended_at
    record_event(ended, :renewal_not_fixed, due_at, %{due_at: due_at, ended_at: ended_at})
  end

  defp record_end(ended, :cancelled, _grace, _ended_at),
    do: record_event(ended, :ended, "cancelled", %{reason: :cancelled})

  # The instant Pro ended: the grace's end, or the cancellation's effective date (truncated to
  # seconds), and only when it has really passed.
  defp grace_end_instant(subscription, reason, now) do
    at =
      case reason do
        :renewal_failed ->
          grace = locked_grace(subscription)
          grace && grace.outcome == nil && grace.grace_ends_at

        :cancelled ->
          subscription.cancel_effective_at
      end

    if match?(%DateTime{}, at) and DateTime.compare(at, now) != :gt,
      do: {:ok, DateTime.truncate(at, :second)},
      else: :error
  end

  defp locked_grace(%Subscription{id: id}) do
    Repo.one(
      from g in RenewalGrace,
        where: g.subscription_id == ^id,
        order_by: [desc: g.due_at],
        limit: 1,
        lock: "FOR UPDATE"
    )
  end

  defp close_grace(%RenewalGrace{outcome: nil} = grace, outcome, now) do
    grace
    |> Ecto.Changeset.change(outcome: outcome, closed_at: DateTime.truncate(now, :second))
    |> Repo.update!()
  end

  defp close_grace(_grace_or_nil, _outcome, _now), do: :ok

  defp note_pro_ended(user_id, reason) do
    case lock_entitlement(user_id) do
      %ProEntitlement{} = entitlement ->
        entitlement |> Ecto.Changeset.change(pro_ended_reason: reason) |> Repo.update!()

      nil ->
        :ok
    end
  end

  defp enqueue_company_cancel(%Subscription{provider_subscription_ref: ref}) when is_binary(ref),
    do: Oban.insert!(CancelEndedSubscription.new(%{"subscription_ref" => ref}))

  defp enqueue_company_cancel(_subscription), do: :ok

  defp apply_pix(event, purchase, user) do
    ref = event["object_id"]
    provider = purchase.provider

    cond do
      payment_exists?(provider, ref) ->
        []

      purchase.method != :pix or event["amount"] != purchase.amount or
          currency_atom(event["currency"]) != purchase.currency ->
        issue(:mismatch, user.id, ref, event["amount"], event["currency"])
        []

      true ->
        pay_pix(event, purchase, user)
    end
  end

  defp pay_pix(event, purchase, user) do
    entitlement = lock_entitlement(user.id)
    now = Clock.utc_now()
    paid_at = from_unix(event["created"]) || now
    covers_from = later(paid_at, entitlement && entitlement.paid_until)
    covers_until = Period.add(covers_from, purchase.plan)

    duplicate? =
      purchase.state == :voided or
        (entitlement != nil and
           DateTime.compare(entitlement.paid_until, DateTime.add(paid_at, @tail_days, :day)) ==
             :gt) or live_subscription?(user.id)

    payment =
      insert_payment(purchase, user, nil, %{
        provider: purchase.provider,
        provider_ref: event["object_id"],
        method: :pix,
        amount: event["amount"],
        currency: currency_atom(event["currency"]),
        paid_at: paid_at,
        covers_from: covers_from,
        covers_until: covers_until
      })

    reminders =
      if purchase.pix_reminder_opt_in,
        do: %{pix_reminders_on_at: now, pix_reminders_off_at: nil},
        else: %{pix_reminders_on_at: nil}

    put_entitlement(entitlement, user.id, covers_until, :pix, reminders)
    pay_purchase(purchase, event)

    if duplicate?,
      do: issue(:duplicate_paid, user.id, event["object_id"], event["amount"], event["currency"])

    finish_payment(user, purchase, payment)
  end

  defp insert_payment(purchase, user, subscription, attrs) do
    %Payment{
      user_id: user.id,
      purchase_id: purchase.id,
      subscription_id: subscription && subscription.id
    }
    |> Payment.changeset(attrs)
    |> Repo.insert!()
  end

  # `paid_until` is the latest end of the applied payments, so the order of arrival never matters.
  defp put_entitlement(nil, user_id, covers_until, source, extra) do
    %ProEntitlement{user_id: user_id}
    |> ProEntitlement.changeset(Map.merge(%{paid_until: covers_until, source: source}, extra))
    |> Repo.insert!()
  end

  defp put_entitlement(%ProEntitlement{} = entitlement, _user_id, covers_until, source, extra) do
    entitlement
    |> ProEntitlement.changeset(
      Map.merge(
        %{
          paid_until: later(entitlement.paid_until, covers_until),
          source: source,
          pro_ended_at: nil,
          pro_ended_reason: nil
        },
        extra
      )
    )
    |> Repo.update!()
  end

  # The money arrived, so the purchase is `paid` whatever state it was in (data-model.md § 2).
  defp pay_purchase(%Purchase{state: :paid}, _event), do: :ok

  defp pay_purchase(purchase, event) do
    purchase
    |> Ecto.Changeset.change(state: :paid, pix_code: nil, pix_qr_url: nil)
    |> then(fn changeset ->
      case event["subscription"] do
        ref when is_binary(ref) and is_nil(purchase.provider_subscription_ref) ->
          Ecto.Changeset.put_change(changeset, :provider_subscription_ref, ref)

        _ ->
          changeset
      end
    end)
    |> Repo.update!()
  end

  # Tier, the confirmation email, the voiding of the account's other unpaid purchases, and the
  # broadcasts to send after the commit.
  defp finish_payment(user, purchase, payment) do
    tier_changed? = user.tier != :pro
    if tier_changed?, do: user |> Ecto.Changeset.change(tier: :pro) |> Repo.update!()

    # A payment converts the account's trial (spec 072, US4): the menu line goes at once.
    converted? = Trials.record_payment!(user.id, payment.paid_at) == :converted

    Oban.insert!(DeliverPaymentConfirmation.new(%{"payment_id" => payment.id}))

    for other_id <-
          Repo.all(
            from p in Purchase,
              where:
                p.user_id == ^user.id and p.state == :awaiting_payment and p.id != ^purchase.id,
              select: p.id
          ) do
      Oban.insert!(VoidPurchase.new(%{"purchase_id" => other_id}))
    end

    broadcasts = [{user.id, {:purchase_updated, purchase.id}}]

    if tier_changed? or converted?,
      do: broadcasts ++ [{user.id, {:tier_changed, :pro}}],
      else: broadcasts
  end

  defp owner_broadcast(%Purchase{user_id: user_id, id: id}, acc) when is_binary(user_id),
    do: acc ++ [{user_id, {:purchase_updated, id}}]

  defp owner_broadcast(_purchase, acc), do: acc

  defp money_issue(kind, event, payment_state) do
    ref = event["object_id"]

    # The payment keeps its row and its period: only its state changes (FR-004, spec 071).
    if is_binary(ref),
      do:
        Repo.update_all(from(p in Payment, where: p.provider_ref == ^ref),
          set: [state: payment_state]
        )

    user_id =
      if is_binary(ref),
        do:
          Repo.one(from p in Payment, where: p.provider_ref == ^ref, select: p.user_id, limit: 1)

    issue(kind, user_id, ref, event["amount"], event["currency"])
    []
  end

  defp issue(kind, user_id, ref, amount, currency) do
    record_issue(%{
      kind: kind,
      user_id: user_id,
      provider_ref: ref,
      amount: if(is_integer(amount), do: amount),
      currency: currency_atom(currency)
    })
  end

  defp currency_atom("usd"), do: :usd
  defp currency_atom("brl"), do: :brl
  defp currency_atom(currency) when currency in [:usd, :brl], do: currency
  defp currency_atom(_currency), do: nil

  defp from_unix(seconds) when is_integer(seconds), do: DateTime.from_unix!(seconds)
  defp from_unix(_seconds), do: nil

  defp later(a, nil), do: a
  defp later(nil, b), do: b
  defp later(a, b), do: if(DateTime.compare(a, b) == :lt, do: b, else: a)

  # Records an issue for the team (FR-027): ids, an amount and a currency only, never a payload.
  # Takes `kind` plus optional `user_id`, `provider_ref`, `amount`, `currency`. Internal to the
  # billing code (the apply path and the webhook, which records `forged` before any job exists);
  # the web layer reads issues through `list_issues/1` only.
  @doc false
  @spec record_issue(map()) :: PaymentIssue.t()
  def record_issue(%{kind: _} = attrs) do
    %PaymentIssue{user_id: Map.get(attrs, :user_id)}
    |> PaymentIssue.changeset(Map.take(attrs, [:kind, :provider_ref, :amount, :currency]))
    |> Repo.insert!()
  end
end
