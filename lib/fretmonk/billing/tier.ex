defmodule Fretmonk.Billing.Tier do
  @moduledoc """
  The one rule that says whether an account is on Pro or Free (spec 072, data-model.md § 5, R-05).

  Pro while sales are closed; Pro while a running or converted trial has not ended; Pro while a
  paid period, a renewal grace (it extends `paid_until`) or a live subscription covers the
  instant; Free otherwise. The latest of the three ends wins and an instant equal to an end is
  already past it, so no gap and no overlap arise.

  `apply!/2` is the only writer of `users.tier` besides the purchase path: the opening and closing
  action, the trial sweep and `Fretmonk.Billing.end_paid_periods/1` all ask `desired/2` and write
  through here.
  """
  import Ecto.Query, only: [from: 2, dynamic: 2]

  alias Fretmonk.Accounts.User
  alias Fretmonk.Billing
  alias Fretmonk.Billing.{ProEntitlement, Sales, Subscription, Trial}
  alias Fretmonk.{Clock, Repo}

  @type tier :: :free | :pro

  @doc "The tier the account should have at `now`, read without locking."
  @spec desired(Ecto.UUID.t(), DateTime.t()) :: tier()
  def desired(user_id, now \\ Clock.utc_now()) when is_binary(user_id) do
    if not Sales.open?() or trial_covering?(user_id, now) or paid_covering?(user_id, now),
      do: :pro,
      else: :free
  end

  @doc """
  Writes `desired/2` to `users.tier` when it differs (locking the user `FOR UPDATE`) and, after
  the commit, broadcasts `{:tier_changed, tier}` on the account's billing topic. Returns the
  tier, or `:gone` when the account no longer exists.
  """
  @spec apply!(Ecto.UUID.t(), DateTime.t()) :: tier() | :gone
  def apply!(user_id, now \\ Clock.utc_now()) when is_binary(user_id) do
    {:ok, result} = Repo.transaction(fn -> apply_in_transaction!(user_id, now) end)

    case result do
      {tier, true} ->
        Phoenix.PubSub.broadcast(Fretmonk.PubSub, Billing.topic(user_id), {:tier_changed, tier})
        tier

      {tier, false} ->
        tier
    end
  end

  @doc """
  The write of `apply!/2` without its own transaction and without the broadcast, for a caller
  that already holds one: returns `{tier, changed?}` (`{:gone, false}` for a missing account)
  and leaves the broadcast to the caller, after its commit.
  """
  @spec apply_in_transaction!(Ecto.UUID.t(), DateTime.t()) :: {tier() | :gone, boolean()}
  def apply_in_transaction!(user_id, now \\ Clock.utc_now()) when is_binary(user_id) do
    case Repo.one(from u in User, where: u.id == ^user_id, lock: "FOR UPDATE") do
      nil ->
        {:gone, false}

      %User{tier: tier} = user ->
        case desired(user_id, now) do
          ^tier ->
            {tier, false}

          other ->
            user |> Ecto.Changeset.change(tier: other) |> Repo.update!()
            {other, true}
        end
    end
  end

  @doc """
  `apply!/2` for every account at once, in the caller's transaction and without the broadcast
  (two set-based `UPDATE`s, so opening sales for thousands of accounts is a few statements): while
  sales are closed every account is Pro; while open an account is Pro exactly when a trial or a
  paid period covers `now`. Returns the `{user_id, tier}` of the accounts that changed, for
  `broadcast/1` after the commit.
  """
  @spec reconcile_all!(DateTime.t()) :: [{Ecto.UUID.t(), tier()}]
  def reconcile_all!(now \\ Clock.utc_now()) do
    if Sales.open?() do
      covering = covering_users(now)

      promoted =
        set_tier(from(u in User, as: :user, where: u.tier == :free, where: ^covering), :pro)

      demoted =
        set_tier(
          from(u in User, as: :user, where: u.tier == :pro, where: ^dynamic([], not (^covering))),
          :free
        )

      promoted ++ demoted
    else
      set_tier(from(u in User, as: :user, where: u.tier == :free), :pro)
    end
  end

  @doc "Tells each account's open pages its tier changed (after the commit that changed it)."
  @spec broadcast([{Ecto.UUID.t(), tier()}]) :: :ok
  def broadcast(changes) do
    # A release `eval` node has no PubSub: its changes show when the pages next load.
    if Process.whereis(Fretmonk.PubSub) do
      for {user_id, tier} <- changes do
        Phoenix.PubSub.broadcast(Fretmonk.PubSub, Billing.topic(user_id), {:tier_changed, tier})
      end
    end

    :ok
  end

  defp set_tier(query, tier) do
    {_count, ids} =
      Repo.update_all(from(u in query, select: u.id, update: [set: [tier: ^tier]]), [])

    Enum.map(ids, &{&1, tier})
  end

  # The same three conditions as `trial_covering?/2` and `paid_covering?/2`, for the `:user` binding.
  defp covering_users(now) do
    trial =
      from t in Trial,
        where:
          t.user_id == parent_as(:user).id and t.state in [:running, :converted] and
            t.ends_at > ^now

    entitlement =
      from e in ProEntitlement,
        where: e.user_id == parent_as(:user).id and e.paid_until > ^now

    subscription =
      from s in Subscription,
        where:
          s.user_id == parent_as(:user).id and s.state in [:active, :past_due] and
            s.current_period_end > ^now

    dynamic(
      [],
      exists(trial) or exists(entitlement) or exists(subscription)
    )
  end

  defp trial_covering?(user_id, now) do
    Repo.exists?(
      from t in Trial,
        where: t.user_id == ^user_id and t.state in [:running, :converted] and t.ends_at > ^now
    )
  end

  defp paid_covering?(user_id, now) do
    Repo.exists?(from e in ProEntitlement, where: e.user_id == ^user_id and e.paid_until > ^now) or
      Repo.exists?(
        from s in Subscription,
          where:
            s.user_id == ^user_id and s.state in [:active, :past_due] and
              s.current_period_end > ^now
      )
  end
end
