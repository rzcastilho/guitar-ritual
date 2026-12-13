defmodule Fretmonk.ModerationFixtures do
  @moduledoc "Test helpers for team moderation of the gallery."

  alias Fretmonk.Moderation
  alias Fretmonk.Templates

  import Fretmonk.AccountsFixtures, only: [user_fixture: 0]
  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 1]
  import Fretmonk.PublicationsFixtures, only: [publication_fixture: 1]

  @doc """
  A persisted team identity with a usable credential, returned as `{identity, token}`.
  Options: `:label` (default: a unique one) and `:days` (default 30).
  """
  def team_identity_fixture(attrs \\ %{}) do
    attrs = Map.new(attrs)
    label = Map.get(attrs, :label, "Moderator #{System.unique_integer([:positive])}")

    {:ok, identity, token} = Templates.grant_identity(label, Map.get(attrs, :days, 30))
    {identity, token}
  end

  @doc """
  A published publication of a fresh user, withdrawn by the team through
  `Moderation.withdraw/3`. Options: `:identity` (default: a fresh one), `:reason`
  (default: "Not appropriate for the gallery.") and `:scope` (default: a fresh user's).
  Returns the publication as stored after the withdrawal.
  """
  def team_withdrawn_publication_fixture(attrs \\ %{}) do
    attrs = Map.new(attrs)

    {identity, attrs} =
      Map.pop_lazy(attrs, :identity, fn -> elem(team_identity_fixture(), 0) end)

    scope = Map.get_lazy(attrs, :scope, fn -> scope_fixture(user_fixture()) end)
    reason = Map.get(attrs, :reason, "Not appropriate for the gallery.")

    publication = publication_fixture(scope)
    {:ok, _result} = Moderation.withdraw(identity, publication.id, %{"reason" => reason})

    Fretmonk.Repo.get!(Fretmonk.Publications.Publication, publication.id)
  end
end
