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
    Provider,
    ProEntitlement,
    Purchase,
    Subscription
  }

  alias Fretmonk.Billing.Workers.{
    ApplyEvent,
    CancelDuplicateSubscription,
    DeliverPaymentConfirmation,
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
  paid (a row in `pro_entitlements`), and never an account a live subscription still covers.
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
             not subscription_covering?(user_id, now) do
          user |> Ecto.Changeset.change(tier: :free) |> Repo.update!()
          true
        else
          false
        end
      end)

    if ended?,
      do: Phoenix.PubSub.broadcast(Fretmonk.PubSub, topic(user_id), {:tier_changed, :free})

    ended?
  end

  defp subscription_covering?(user_id, now) do
    Repo.exists?(
      from s in Subscription,
        where:
          s.user_id == ^user_id and s.state in [:active, :past_due] and
            s.current_period_end > ^now
    )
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

  # -- apply ----------------------------------------------------------------------------------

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

  defp apply_type("customer.subscription.deleted", event) do
    case subscription_by_ref(event["object_id"]) do
      nil -> []
      subscription -> subscription |> Ecto.Changeset.change(state: :ended) |> Repo.update!() && []
    end
  end

  defp apply_type("charge.refunded", event), do: money_issue(:refund, event)
  defp apply_type("charge.dispute.created", event), do: money_issue(:chargeback, event)
  defp apply_type(_type, _event), do: []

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
    {amount, currency} = expected(subscription, purchase)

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

  defp expected(nil, purchase), do: {purchase.amount, purchase.currency}
  defp expected(subscription, _purchase), do: {subscription.amount, subscription.currency}

  defp pay_card(event, purchase, user, subscription) do
    entitlement = lock_entitlement(user.id)
    now = Clock.utc_now()
    paid_at = from_unix(event["paid_at"]) || now
    first? = is_nil(subscription)
    duplicate? = first? and live_subscription?(user.id)

    {covers_from, covers_until} =
      card_coverage(event, purchase, entitlement, paid_at, first?, duplicate?)

    subscription =
      cond do
        duplicate? -> nil
        first? -> insert_subscription(purchase, user, event, covers_until)
        true -> renew_subscription(subscription, covers_until)
      end

    payment =
      insert_payment(purchase, user, subscription, %{
        provider: purchase.provider,
        provider_ref: event["object_id"],
        method: :card,
        amount: event["amount"],
        currency: currency_atom(event["currency"]),
        paid_at: paid_at,
        covers_from: covers_from,
        covers_until: covers_until
      })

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

    finish_payment(user, purchase, payment)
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
    %Subscription{user_id: user.id, purchase_id: purchase.id}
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

  defp renew_subscription(subscription, covers_until) do
    subscription
    |> Ecto.Changeset.change(
      state: :active,
      current_period_end: later(subscription.current_period_end, covers_until)
    )
    |> Repo.update!()
  end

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
      Map.merge(%{paid_until: later(entitlement.paid_until, covers_until), source: source}, extra)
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
    if tier_changed?, do: broadcasts ++ [{user.id, {:tier_changed, :pro}}], else: broadcasts
  end

  defp owner_broadcast(%Purchase{user_id: user_id, id: id}, acc) when is_binary(user_id),
    do: acc ++ [{user_id, {:purchase_updated, id}}]

  defp owner_broadcast(_purchase, acc), do: acc

  defp money_issue(kind, event) do
    ref = event["object_id"]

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
