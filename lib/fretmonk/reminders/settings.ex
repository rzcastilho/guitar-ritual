defmodule Fretmonk.Reminders.Settings do
  @moduledoc """
  The reminder setting of one account (data-model.md § 1): the switch, the time of day, the saved
  time zone and the state the sending rules read.

  `user_id`, `time_zone` (after the first insert), `armed_at`, `stopped_reason`,
  `rejection_count` and `unsubscribe_token` are never cast from form params.
  """
  use Ecto.Schema

  import Ecto.Changeset

  alias Fretmonk.Accounts.User

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @type t :: %__MODULE__{}

  schema "reminder_settings" do
    belongs_to :user, User
    field :enabled, :boolean, default: false
    field :time_of_day, :time, default: ~T[19:00:00]
    field :time_zone, :string
    field :armed_at, :utc_datetime
    field :stopped_reason, Ecto.Enum, values: [:rejected]
    field :rejection_count, :integer, default: 0
    field :unsubscribe_token, :binary

    timestamps(type: :utc_datetime)
  end

  @doc """
  The form changeset: casts only `enabled` and `time_of_day` and applies the transitions of
  data-model.md § 1. `now` stamps `armed_at` when the switch turns on or the time changes while on.
  """
  def save_changeset(%__MODULE__{} = settings, attrs, %DateTime{} = now) do
    now = DateTime.truncate(now, :second)

    settings
    |> cast(attrs, [:enabled, :time_of_day])
    |> validate_required([:enabled, :time_of_day, :time_zone])
    |> validate_time_step()
    |> validate_time_zone()
    |> arm(now)
    |> put_unsubscribe_token()
    |> foreign_key_constraint(:user_id)
    |> unique_constraint(:user_id, name: :reminder_settings_user_id_index)
    |> check_constraint(:time_of_day, name: :reminder_settings_time_step)
  end

  @doc """
  Switches the saved zone to `zone` (the "use this device's zone" action) and re-arms the setting.
  Not reachable from form params.
  """
  def zone_changeset(%__MODULE__{} = settings, zone, %DateTime{} = now) do
    settings
    |> change(time_zone: zone, armed_at: DateTime.truncate(now, :second))
    |> validate_required([:time_zone])
    |> validate_time_zone()
  end

  @doc "Whether `zone` is a known IANA time zone identifier."
  def valid_time_zone?(zone) when is_binary(zone) and zone != "" do
    byte_size(zone) <= 64 and match?({:ok, _}, DateTime.now(zone, Tz.TimeZoneDatabase))
  end

  def valid_time_zone?(_zone), do: false

  # Fifteen-minute steps, no seconds (FR-004).
  defp validate_time_step(changeset) do
    validate_change(changeset, :time_of_day, fn :time_of_day, %Time{} = time ->
      if time.second == 0 and rem(time.minute, 15) == 0 and time.microsecond == {0, 0},
        do: [],
        else: [time_of_day: "must be a multiple of 15 minutes"]
    end)
  end

  defp validate_time_zone(changeset) do
    validate_change(changeset, :time_zone, fn :time_zone, zone ->
      if valid_time_zone?(zone), do: [], else: [time_zone: "is not a known time zone"]
    end)
  end

  defp arm(changeset, now) do
    enabled? = get_field(changeset, :enabled)

    turned_on? = enabled? and get_change(changeset, :enabled) == true
    time_changed? = enabled? and not is_nil(get_change(changeset, :time_of_day))
    unarmed? = is_nil(get_field(changeset, :armed_at))

    changeset
    |> then(
      &if(turned_on? or time_changed? or unarmed?, do: put_change(&1, :armed_at, now), else: &1)
    )
    |> then(
      &if(turned_on?,
        do: &1 |> put_change(:rejection_count, 0) |> put_change(:stopped_reason, nil),
        else: &1
      )
    )
  end

  defp put_unsubscribe_token(changeset) do
    if is_nil(get_field(changeset, :unsubscribe_token)),
      do: put_change(changeset, :unsubscribe_token, :crypto.strong_rand_bytes(32)),
      else: changeset
  end
end
