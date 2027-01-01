defmodule Fretmonk.Entitlements do
  @moduledoc """
  The one place that answers "what may this account do?" (feature 057, FR-003).

  Every tier-dependent check and screen reads this module; no other module holds a
  tier-dependent number. The Pro table equals today's behaviour (FR-004); the Free table is
  recorded but applies to nobody (FR-006). `:unlimited` is an explicit value, never a large number.

  Two further groups live here (data-model.md § 3):

    * capabilities, a set per tier, with no caller outside tests in this feature;
    * safety limits, the same for every account (`safety/1`), never `:unlimited`.

  Nothing here reads params, session or client data (FR-012), and nothing writes the tier (FR-013).
  See `specs/057-account-tiers/contracts/entitlements-api.md`.
  """

  import Ecto.Query, only: [from: 2]

  require Logger

  alias Fretmonk.Accounts.{Scope, User}
  alias Fretmonk.{Clock, Repo}

  @type tier :: :free | :pro
  @type limit :: non_neg_integer() | :unlimited
  @type limit_key ::
          :exercises
          | :plans
          | :active_plans
          | :clips_per_exercise
          | :audio_links_per_exercise
          | :tablatures_per_exercise
          | :kept_takes_per_exercise
          | :history_weeks
  @type capability ::
          :clip_speed
          | :audio_speed
          | :add_backing_audio
          | :speed_trainer
          | :note_reader
          | :edit_fretboard_regions
          | :edit_caged
          | :edit_drawings
          | :view_fretboard_regions
          | :view_caged
          | :view_drawings
  @type safety_key ::
          :blocks_per_day
          | :measures_per_tablature
          | :take_ms
          | :publications_per_window
          | :publication_window_s
  @type t :: %{
          tier: tier(),
          limits: %{limit_key() => limit()},
          capabilities: MapSet.t(capability())
        }
  @type subject :: t() | Scope.t() | User.t()
  @type currency :: :usd | :brl
  @type plan :: :monthly | :yearly
  @type comparison :: %{free: t(), pro: t(), pro_tools: [String.t()]}

  @view_capabilities [:view_fretboard_regions, :view_caged, :view_drawings]

  @pro_capabilities MapSet.new(
                      [
                        :clip_speed,
                        :audio_speed,
                        :add_backing_audio,
                        :speed_trainer,
                        :note_reader,
                        :edit_fretboard_regions,
                        :edit_caged,
                        :edit_drawings
                      ] ++ @view_capabilities
                    )

  @free_capabilities MapSet.new(@view_capabilities)

  @pro %{
    tier: :pro,
    limits: %{
      exercises: :unlimited,
      plans: 100,
      active_plans: 3,
      clips_per_exercise: 20,
      audio_links_per_exercise: 20,
      tablatures_per_exercise: 8,
      kept_takes_per_exercise: :unlimited,
      history_weeks: :unlimited
    },
    capabilities: @pro_capabilities
  }

  @free %{
    tier: :free,
    limits: %{
      exercises: 30,
      plans: 3,
      active_plans: 1,
      clips_per_exercise: 3,
      audio_links_per_exercise: 0,
      tablatures_per_exercise: 1,
      kept_takes_per_exercise: 1,
      history_weeks: 4
    },
    capabilities: @free_capabilities
  }

  @safety %{
    blocks_per_day: 30,
    measures_per_tablature: 16,
    take_ms: 120_000,
    publications_per_window: 5,
    publication_window_s: 86_400
  }

  @doc "Both tiers side by side, for review and tests (SC-007)."
  @spec tiers() :: %{free: t(), pro: t()}
  def tiers, do: %{free: @free, pro: @pro}

  @doc """
  The entry of a tier. `:free`/`"free"` give Free, `:pro`/`"pro"` give Pro; anything else
  (nil, an unknown atom or string) gives Pro and logs a warning (R-05): a defect to report,
  never a lock or an unlock.
  """
  @spec for_tier(term()) :: t()
  def for_tier(tier) when tier in [:free, "free"], do: @free
  def for_tier(tier) when tier in [:pro, "pro"], do: @pro

  def for_tier(_unknown) do
    Logger.warning("entitlements: unknown account tier, using the pro entry")
    @pro
  end

  @doc "The entry of the user struct's tier; an unknown tier gives Pro (the log names the user id only)."
  @spec for_user(User.t()) :: t()
  def for_user(%User{tier: tier}) when tier in [:free, :pro], do: for_tier(tier)

  def for_user(%User{id: id}) do
    Logger.warning("entitlements: unknown account tier for user #{id}, using the pro entry")
    @pro
  end

  @doc "The entry of the user loaded for this request or mount."
  @spec for_scope(Scope.t()) :: t()
  def for_scope(%Scope{user: %User{} = user}), do: for_user(user)

  @doc """
  The entry a live session uses (spec 072, FR-012, FR-016, R-13). `scope` is the one the session
  mounted with, so while `now - mounted_at < session_bound_ms/0` the entry is the mount-time one:
  a trial that ends under a session does not take its tools away. Past the bound the tier is read
  again (`for_user_id/1`) and a new server check sees what the account is now; the session is not
  closed and facts it queued are still accepted.
  """
  @spec for_session(Scope.t(), DateTime.t(), DateTime.t()) :: t()
  def for_session(scope, mounted_at, now \\ Clock.utc_now())

  def for_session(%Scope{user: %User{id: id}} = scope, %DateTime{} = mounted_at, now) do
    if DateTime.diff(now, mounted_at, :millisecond) < session_bound_ms(),
      do: for_scope(scope),
      else: for_user_id(id)
  end

  @doc """
  Reads `users.tier` now (one `SELECT tier`). Used inside write transactions so a check
  sees the stored tier (R-06). A missing row gives Pro.
  """
  @spec for_user_id(Ecto.UUID.t()) :: t()
  def for_user_id(user_id) do
    case Repo.one(from u in User, where: u.id == ^user_id, select: u.tier) do
      nil -> @pro
      tier -> for_tier(tier)
    end
  end

  @doc "The entry that applies to team content (templates, team gallery plans), FR-017."
  @spec team_content() :: t()
  def team_content, do: @pro

  @doc "The value of `key` for the subject's tier."
  @spec limit(subject(), limit_key()) :: limit()
  def limit(subject, key), do: Map.fetch!(entry(subject).limits, key)

  @doc "True when `limit` is `:unlimited` or `count` is below it."
  @spec within?(non_neg_integer(), limit()) :: boolean()
  def within?(_count, :unlimited), do: true
  def within?(count, limit) when is_integer(count) and is_integer(limit), do: count < limit

  @doc "The opposite of `within?/2`."
  @spec at_limit?(non_neg_integer(), limit()) :: boolean()
  def at_limit?(count, limit), do: not within?(count, limit)

  @doc """
  The growth rule (feature 068): a collection may grow when `limit` is `:unlimited`, when the
  new count fits under the limit, or when it does not exceed what is already stored, so an
  over-the-limit collection can shrink or stay the same but never grow.
  """
  @spec growth_allowed?(non_neg_integer(), non_neg_integer(), limit()) :: boolean()
  def growth_allowed?(_stored_count, _new_count, :unlimited), do: true

  def growth_allowed?(stored_count, new_count, limit)
      when is_integer(stored_count) and is_integer(new_count) and is_integer(limit),
      do: new_count <= limit or new_count <= stored_count

  @doc "Whether the subject's tier includes `capability`. No caller outside tests (FR-006)."
  @spec capability?(subject(), capability()) :: boolean()
  def capability?(subject, capability),
    do: MapSet.member?(entry(subject).capabilities, capability)

  @doc """
  The capabilities of the Pro set the subject lacks, as sorted names (feature 069, FR-001): the
  Pro tools a screen marks and explains. `[]` on Pro and on an unknown tier (which maps to Pro).
  The `:view_*` capabilities are in every tier's set, so they are never listed.
  """
  @spec locked_tools(subject()) :: [String.t()]
  def locked_tools(subject) do
    @pro_capabilities
    |> MapSet.difference(entry(subject).capabilities)
    |> Enum.map(&Atom.to_string/1)
    |> Enum.sort()
  end

  @doc "A safety limit: the same for every account (FR-007), never `:unlimited`."
  @spec safety(safety_key()) :: pos_integer()
  def safety(key), do: Map.fetch!(@safety, key)

  @minimum_purchase_age 18

  @doc """
  The four prices in minor units, keyed `{currency, plan}` (spec 070, R-04). `nil` means the team
  has not set that price yet. The numbers live in config, nowhere else.
  """
  @spec prices() :: %{{currency(), plan()} => pos_integer() | nil}
  def prices do
    :fretmonk
    |> Application.get_env(__MODULE__, [])
    |> Keyword.get(:prices, %{})
    |> then(&Map.merge(unset_prices(), &1))
  end

  @doc "The price of `plan` in `currency`, or `:unset`."
  @spec price(currency(), plan()) :: {:ok, pos_integer()} | :unset
  def price(currency, plan) do
    case Map.get(prices(), {currency, plan}) do
      cents when is_integer(cents) and cents > 0 -> {:ok, cents}
      _ -> :unset
    end
  end

  @doc "True when all four prices are set."
  @spec prices_set?() :: boolean()
  def prices_set?,
    do: Enum.all?(unset_prices(), fn {key, _} -> match?({:ok, _}, price_of(key)) end)

  @doc "The age from which an account may buy Pro (FR-007)."
  @spec minimum_purchase_age() :: pos_integer()
  def minimum_purchase_age, do: @minimum_purchase_age

  @doc "Calendar days a failed renewal keeps Pro while the customer fixes the card (spec 071, FR-008)."
  @spec renewal_grace_days() :: pos_integer()
  def renewal_grace_days, do: setting(:renewal_grace_days, 7)

  @doc "The fewest retries the payment company makes during a grace (spec 071, FR-008)."
  @spec minimum_renewal_retries() :: pos_integer()
  def minimum_renewal_retries, do: setting(:minimum_renewal_retries, 3)

  @doc "Milliseconds a call to the payment company may take before it counts as down (FR-022)."
  @spec provider_wait_ms() :: pos_integer()
  def provider_wait_ms, do: setting(:provider_wait_ms, 5_000)

  @doc "Days of Pro every account gets once sales open (spec 072, FR-004)."
  @spec trial_days() :: pos_integer()
  def trial_days, do: setting(:trial_days, 14)

  @doc "Hours before a trial ends when the account is told (spec 072, FR-014)."
  @spec trial_notice_hours() :: pos_integer()
  def trial_notice_hours, do: setting(:trial_notice_hours, 72)

  @doc "Milliseconds after which a live session re-reads the tier (spec 072, FR-016)."
  @spec session_bound_ms() :: pos_integer()
  def session_bound_ms, do: setting(:session_bound_ms, 14_400_000)

  @doc "Days after a trial ends in which a payment still counts as its conversion (spec 072, R-11)."
  @spec conversion_window_days() :: pos_integer()
  def conversion_window_days, do: setting(:conversion_window_days, 7)

  @doc "Hours a failed trial email is retried before it counts as failed (spec 072, FR-006)."
  @spec email_retry_window_hours() :: pos_integer()
  def email_retry_window_hours, do: setting(:email_retry_window_hours, 24)

  @doc "The seller named on receipts (FR-004); both values are `nil` until the team sets them."
  @spec seller() :: %{name: String.t() | nil, identification: String.t() | nil}
  def seller do
    seller = setting(:seller, %{})

    %{name: Map.get(seller, :name), identification: Map.get(seller, :identification)}
  end

  defp setting(key, default) do
    :fretmonk
    |> Application.get_env(__MODULE__, [])
    |> Keyword.get(key, default)
  end

  @doc """
  What the plans page renders (FR-001): both tiers side by side and the Pro tools Free lacks.
  Equals `for_tier/1` and `locked_tools(:free)`, so the page never restates a number.
  """
  @spec comparison() :: comparison()
  def comparison do
    %{free: for_tier(:free), pro: for_tier(:pro), pro_tools: locked_tools(for_tier(:free))}
  end

  defp price_of({currency, plan}), do: price(currency, plan)

  defp unset_prices do
    for currency <- [:usd, :brl],
        plan <- [:monthly, :yearly],
        into: %{},
        do: {{currency, plan}, nil}
  end

  defp entry(%Scope{} = scope), do: for_scope(scope)
  defp entry(%User{} = user), do: for_user(user)
  defp entry(%{tier: _, limits: _, capabilities: _} = entitlements), do: entitlements
end
