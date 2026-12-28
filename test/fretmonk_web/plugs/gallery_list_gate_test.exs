defmodule FretmonkWeb.Plugs.GalleryListGateTest do
  @moduledoc """
  The rate limit of the gallery list (spec 060, US6, FR-021, SC-008): 60 openings a minute per
  client address, in a bucket apart from the plan pages', and never for a patch or "show more".
  """
  use FretmonkWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Fretmonk.GalleryFixtures
  import Fretmonk.TemplatesFixtures

  alias FretmonkWeb.PublicPlanLimiter

  setup do
    template_fixture(%{key: "chromatic-1-2-3-4"})
    load_plans!([plan_input(%{key: "week"})])
    :ok = PublicPlanLimiter.reset()
    on_exit(fn -> PublicPlanLimiter.reset() end)
    :ok
  end

  defp other_address(conn), do: %{conn | remote_ip: FretmonkWeb.ConnCase.unique_remote_ip()}

  defp hits(conn) do
    key = {:gallery_list, conn.remote_ip}
    :ets.select(PublicPlanLimiter.table(), [{{{key, :_, :_}}, [], [true]}]) |> length()
  end

  test "serves 60 openings, then answers 429 with the retry hint and no plan content", %{
    conn: conn
  } do
    for _ <- 1..60 do
      response = get(conn, ~p"/gallery")
      assert html_response(response, 200) =~ "gallery-heading"
      assert get_resp_header(response, "x-robots-tag") == []
    end

    limited = get(conn, ~p"/gallery")
    html = html_response(limited, 429)

    assert [retry_after] = get_resp_header(limited, "retry-after")
    assert String.to_integer(retry_after) in 1..60
    assert get_resp_header(limited, "cache-control") == ["no-store, private"]
    assert get_resp_header(limited, "x-robots-tag") == ["noindex"]

    document = LazyHTML.from_fragment(html)
    assert document |> LazyHTML.query("#plan-rate-limited") |> Enum.count() == 1
    assert document |> LazyHTML.query("#gallery_plans, #gallery-filters") |> Enum.empty?()
  end

  test "another address reads at the same time", %{conn: conn} do
    :ok = PublicPlanLimiter.exhaust(:gallery_list, conn.remote_ip)
    assert html_response(get(conn, ~p"/gallery"), 429)

    assert html_response(get(other_address(conn), ~p"/gallery"), 200) =~ "gallery-heading"
  end

  test "plan pages stay readable from an address whose list opening is refused", %{conn: conn} do
    :ok = PublicPlanLimiter.exhaust(:gallery_list, conn.remote_ip)
    assert html_response(get(conn, ~p"/gallery"), 429)

    assert html_response(get(conn, ~p"/gallery/plans/week"), 200) =~ "gallery-plan"
  end

  test "exhausting the plan pages leaves the list readable", %{conn: conn} do
    :ok = PublicPlanLimiter.exhaust(:plan_page, conn.remote_ip)
    assert html_response(get(conn, ~p"/gallery/plans/week"), 429)

    assert html_response(get(conn, ~p"/gallery"), 200) =~ "gallery-heading"
  end

  test "a signed-in reader is counted by address too", %{conn: conn} do
    %{conn: signed_in} = register_and_sign_in(%{conn: conn})
    :ok = PublicPlanLimiter.exhaust(:gallery_list, signed_in.remote_ip)

    assert html_response(get(signed_in, ~p"/gallery"), 429) =~ "plan-rate-limited"
  end

  test "the list reads again once the window has room", %{conn: conn} do
    :ok = PublicPlanLimiter.exhaust(:gallery_list, conn.remote_ip)
    assert html_response(get(conn, ~p"/gallery"), 429)

    :ok = PublicPlanLimiter.reset()
    assert html_response(get(conn, ~p"/gallery"), 200)
  end

  test "filter patches and show more on a mounted view never reach the gate", %{conn: conn} do
    load_plans!(for n <- 1..25, do: plan_input(%{key: "plan-#{n}"}))

    {:ok, view, _html} = live(conn, ~p"/gallery")
    assert hits(conn) == 1

    for level <- ~w(beginner intermediate advanced beginner) do
      view |> form("#gallery-filters", %{"level" => level}) |> render_change()
    end

    render_patch(view, ~p"/gallery?level=beginner&topic=scales")
    render_patch(view, ~p"/gallery")
    assert has_element?(view, "#gallery-show-more")
    view |> element("#gallery-show-more") |> render_click()

    assert hits(conn) == 1
  end
end
