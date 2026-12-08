defmodule GuitarRitual.Templates.ChangesTest do
  use GuitarRitual.DataCase, async: true

  import GuitarRitual.TemplatesFixtures

  alias GuitarRitual.Templates
  alias GuitarRitual.Templates.TemplateChange

  setup do
    identity = team_identity_fixture(label: "Bruno Lima")
    item = template_attrs(%{"key" => "audit-1"})
    {:ok, _} = Templates.apply_batch(identity, %{"templates" => [item]})
    %{identity: identity, change: Repo.get_by!(TemplateChange, template_key: "audit-1")}
  end

  test "a record holds label, action, key and a UTC time", %{identity: identity, change: change} do
    assert change.identity_label == "Bruno Lima"
    assert change.team_identity_id == identity.id
    assert change.action == "load"
    assert change.template_key == "audit-1"
    assert change.inserted_at.time_zone == "Etc/UTC"
    assert DateTime.diff(DateTime.utc_now(), change.inserted_at) < 60
  end

  test "the trigger refuses UPDATE", %{change: change} do
    assert_raise Postgrex.Error, ~r/append-only/, fn ->
      Repo.query!("UPDATE template_changes SET action = 'update' WHERE id = $1", [
        Ecto.UUID.dump!(change.id)
      ])
    end
  end

  test "the trigger refuses DELETE", %{change: change} do
    assert_raise Postgrex.Error, ~r/append-only/, fn ->
      Repo.query!("DELETE FROM template_changes WHERE id = $1", [Ecto.UUID.dump!(change.id)])
    end
  end

  test "the identity cannot be deleted while records reference it", %{identity: identity} do
    assert_raise Ecto.ConstraintError, fn ->
      Repo.delete!(identity)
    end
  end
end
