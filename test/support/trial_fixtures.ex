defmodule Fretmonk.TrialFixtures do
  @moduledoc """
  Trials in each state the trial tests meet (spec 072): `running`, `paused`, `ended`,
  `converted`. They write the row the grant, the closing action, the sweep or a payment would
  have left, so a test starts from a known state without going through them.
  """
  alias Fretmonk.Billing.Trial
  alias Fretmonk.{Entitlements, Repo}

  @day 86_400

  @doc """
  Inserts, or replaces, the trial of `user` (a user or an id) and returns it.

  Options: `:state` (default `:running`), `:starts_at` (default now), `:origin` (default
  `:at_sign_up`), `:ends_at` (default `starts_at` plus the trial days), `:remaining_seconds`
  (default one day, for `:paused`), `:converted_at` (default `starts_at`, for `:converted`), and
  any other column of `trials`.
  """
  @spec trial_fixture(Fretmonk.Accounts.User.t() | Ecto.UUID.t(), keyword()) :: Trial.t()
  def trial_fixture(user, attrs \\ [])

  def trial_fixture(%{id: user_id}, attrs), do: trial_fixture(user_id, attrs)

  def trial_fixture(user_id, attrs) when is_binary(user_id) do
    attrs = Map.new(attrs)
    state = Map.get(attrs, :state, :running)
    starts_at = Map.get(attrs, :starts_at, DateTime.utc_now(:second))

    defaults = %{
      origin: :at_sign_up,
      state: state,
      starts_at: starts_at,
      ends_at: DateTime.add(starts_at, Entitlements.trial_days() * @day, :second),
      remaining_seconds: if(state == :paused, do: @day),
      converted_at: if(state == :converted, do: starts_at)
    }

    # Replaces the trial an account made while sales were open already has (one row per account).
    fields = Map.merge(defaults, attrs)

    Repo.insert!(struct!(%Trial{user_id: user_id}, fields),
      on_conflict: {:replace_all_except, [:user_id, :inserted_at]},
      conflict_target: [:user_id]
    )
  end
end
