defmodule Fretmonk.Metrics.FeatureUse do
  @moduledoc """
  One anonymous fact: this account used this feature on this calendar day (feature 058).

  Nothing else is stored. There is no foreign key to `users`: when the account is removed a
  database trigger replaces `account_id` by the random id shared with the person's
  `usage_events`.
  """

  use Ecto.Schema

  @primary_key false
  schema "feature_use_events" do
    field :account_id, :binary_id, primary_key: true
    field :feature, Ecto.Enum, values: Fretmonk.Metrics.features(), primary_key: true
    field :date, :date, primary_key: true
  end
end
