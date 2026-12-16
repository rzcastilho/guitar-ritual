defmodule FretmonkWeb.TestSupportGalleryTest do
  use FretmonkWeb.ConnCase, async: true

  import Ecto.Query

  alias Fretmonk.Exercises.Exercise
  alias Fretmonk.Gallery.{PlanChange, ReadyPlan}
  alias Fretmonk.Publications.Publication
  alias Fretmonk.Repo

  defp templates, do: from(e in Exercise, where: is_nil(e.user_id))

  defp json_conn(conn), do: put_req_header(conn, "accept", "application/json")

  test "starter-plans applies templates and plans through the team operation", %{conn: conn} do
    body = conn |> json_conn() |> post("/__test__/team/starter-plans") |> json_response(200)

    assert length(body["plans"]) >= 6
    assert Enum.all?(body["plans"], &(&1["status"] == "loaded"))
    assert Repo.aggregate(PlanChange, :count) == length(body["plans"])
  end

  test "seed-many inserts listed plans without records", %{conn: conn} do
    conn = conn |> json_conn() |> post("/__test__/gallery/seed-many", %{"count" => 25})
    assert response(conn, 204)
    assert Repo.aggregate(ReadyPlan, :count) == 25
    assert Repo.aggregate(PlanChange, :count) == 0

    assert conn
           |> recycle()
           |> json_conn()
           |> post("/__test__/gallery/seed-many", %{"count" => 0})
           |> response(400)
  end

  test "delete plans and delete templates leave no gallery rows", %{conn: conn} do
    conn |> json_conn() |> post("/__test__/team/starter-plans") |> json_response(200)

    assert conn |> recycle() |> json_conn() |> delete("/__test__/team/plans") |> response(204)
    assert Repo.aggregate(ReadyPlan, :count) == 0
    assert Repo.exists?(templates())

    conn |> recycle() |> json_conn() |> post("/__test__/team/starter-plans") |> json_response(200)
    assert conn |> recycle() |> json_conn() |> delete("/__test__/team/templates") |> response(204)
    assert Repo.aggregate(ReadyPlan, :count) == 0
    refute Repo.exists?(templates())
  end

  test "delete plans also removes community publications", %{conn: conn} do
    Fretmonk.PublicationsFixtures.publication_fixture(
      Fretmonk.ReportsFixtures.reporter_scope_fixture()
    )

    assert Repo.exists?(Publication)
    assert conn |> json_conn() |> delete("/__test__/team/plans") |> response(204)
    refute Repo.exists?(Publication)
  end
end
