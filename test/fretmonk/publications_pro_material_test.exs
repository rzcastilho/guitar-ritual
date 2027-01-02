defmodule Fretmonk.PublicationsProMaterialTest do
  @moduledoc """
  Feature 069, US5 (FR-014): publishing is a free-daily-loop action. A Free account publishes a
  plan whose exercises hold unchanged Pro material and a block with Note Reader as a Pro account
  does, and the publication holds the same document.
  """
  use Fretmonk.DataCase, async: false

  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 0]
  import Fretmonk.FreeTierHelpers, only: [seed_pro_material: 1, set_tier: 2]
  import Fretmonk.PublicationsFixtures, only: [publish_params: 0]

  alias Fretmonk.Publications

  setup do
    scope = set_tier(scope_fixture(), :free)
    %{scope: scope, material: seed_pro_material(scope)}
  end

  defp publish(scope, plan) do
    params = publish_params()
    assert {:ok, %{digest: digest}} = Publications.preview(scope, plan.id, params)

    assert {:ok, %{publication: publication, duplicate: false}} =
             Publications.publish(scope, Ecto.UUID.generate(), plan.id, %{
               form: params,
               digest: digest
             })

    {digest, publication}
  end

  test "a Free account publishes it and the document carries every Pro part", %{
    scope: scope,
    material: %{plan: plan}
  } do
    assert Fretmonk.Repo.reload!(scope.user).tier == :free

    {_digest, publication} = publish(scope, plan)

    assert publication.status == :published
    assert publication.user_id == scope.user.id
    # Note Reader is never published (R-12): the block's own tools are not part of the document.
    assert [%{"exercise" => key, "tools" => []}] = publication.content["blocks"]

    assert %{"audio" => audio, "tablatures" => tablatures, "fretboard" => fretboard} =
             Enum.find(publication.content["exercises"], &(&1["ref"] == key))

    assert length(audio) == 3
    assert length(tablatures) == 3
    assert fretboard["region"]["kind"] == "caged"
    assert length(fretboard["marks"]) == 2
  end

  test "the publication is identical to the one a Pro account gets", %{
    scope: scope,
    material: %{plan: plan}
  } do
    {free_digest, free} = publish(scope, plan)

    # Withdraw, change the tier, publish the same plan again: same preview, same document.
    assert {:ok, _} = Publications.withdraw(scope, Ecto.UUID.generate(), plan.id)
    pro = set_tier(scope, :pro)
    {pro_digest, pro_publication} = publish(pro, plan)

    assert free_digest == pro_digest
    assert free.content == pro_publication.content
    assert free.content_digest == pro_publication.content_digest

    assert {free.title, free.level, free.topics, free.study_days, free.weekly_minutes} ==
             {pro_publication.title, pro_publication.level, pro_publication.topics,
              pro_publication.study_days, pro_publication.weekly_minutes}
  end
end
