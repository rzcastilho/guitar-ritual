defmodule FretmonkWeb.PlansLiveTest do
  use FretmonkWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Ecto.Query, only: [from: 2]
  import Fretmonk.ExercisesFixtures
  import Fretmonk.PlansFixtures, except: [change: 1, change: 2]

  alias Fretmonk.Plans

  setup :register_and_sign_in
  setup %{user: user}, do: %{scope: scope_fixture(user)}

  defp plan_names(scope), do: Enum.map(Plans.list_plans(scope), & &1.name)

  test "signed-out visitors are redirected to sign in" do
    assert {:error, {:redirect, %{to: "/sign-in?return_to=%2Fplans"}}} =
             live(Phoenix.ConnTest.build_conn(), ~p"/plans")
  end

  describe "the list" do
    setup %{scope: scope} do
      first = plan_fixture(scope, name: "Alpha", active: true)
      second = plan_fixture(scope, name: "Bravo", active: false)
      %{first: first, second: second}
    end

    test "lists the plans, active first, with the Ativo tag only on the active one", %{
      conn: conn,
      first: first,
      second: second
    } do
      {:ok, view, _} = live(conn, ~p"/plans")

      assert has_element?(view, "#plans-heading")
      assert has_element?(view, "#plans-back[href='/plan']")
      assert has_element?(view, "#plans-list li#plans-#{first.id}[data-active]")
      assert has_element?(view, "#plans-list li#plans-#{second.id}")
      refute has_element?(view, "#plans-#{second.id}[data-active]")
      assert has_element?(view, "#plans-active-tag-#{first.id}")
      refute has_element?(view, "#plans-active-tag-#{second.id}")
      refute has_element?(view, "#plans-activate-#{first.id}")
      assert has_element?(view, "#plans-activate-#{second.id}")
      assert has_element?(view, "#plans-open-#{second.id}[href='/plan/#{second.id}']")
      refute has_element?(view, "#plans-no-active-notice")
      refute has_element?(view, "#plans-empty")
    end

    test "summarises the week of each plan", %{
      conn: conn,
      scope: scope,
      first: first,
      second: second
    } do
      exercise = exercise_fixture(scope)
      block_fixture(scope, first, exercise, %{day: 1, duration_minutes: 30})
      block_fixture(scope, first, exercise, %{day: 3, duration_minutes: 30})

      {:ok, view, _} = live(conn, ~p"/plans")

      assert has_element?(view, "#plans-summary-#{first.id}", "2")
      assert has_element?(view, "#plans-summary-#{first.id}", "1h 00")
      assert has_element?(view, "#plans-summary-#{second.id}", "Ainda sem blocos")
    end

    test "a copy from the gallery carries the Copiado de tag, an own plan does not", %{
      conn: conn,
      scope: scope,
      first: first
    } do
      source = Fretmonk.GalleryFixtures.shared_template_plan!()

      {:ok, %{plan: copy}} =
        Plans.copy_ready_plan(scope, Ecto.UUID.generate(), source.key)

      {:ok, view, _} = live(conn, ~p"/plans")

      assert has_element?(view, "#plans-copied-tag-#{copy.id}", "Copiado do time Fretmonk")
      refute has_element?(view, "#plans-copied-tag-#{copy.id}", "Copiado de ")
      assert has_element?(view, "#plans-header #plans-back")
      refute has_element?(view, "#plans-copied-tag-#{first.id}")
    end

    test "never lists another user's plans", %{conn: conn} do
      other = scope_fixture()
      plan_fixture(other, name: "Not yours")

      {:ok, view, _} = live(conn, ~p"/plans")
      refute render(view) =~ "Not yours"
    end

    test "the delete button is the two-press control naming the plan", %{
      conn: conn,
      first: first
    } do
      {:ok, view, _} = live(conn, ~p"/plans")

      assert has_element?(
               view,
               "#plans-delete-#{first.id}[data-two-press-delete][data-delete-event='delete_plan'][data-plan-id='#{first.id}'][data-state='idle']"
             )

      assert has_element?(view, "#plans-delete-hint-#{first.id}")
    end
  end

  describe "actions" do
    setup %{scope: scope} do
      first = plan_fixture(scope, name: "Alpha", active: true)
      second = plan_fixture(scope, name: "Bravo", active: false)
      %{first: first, second: second}
    end

    test "Tornar ativo adds a second tag", %{
      conn: conn,
      scope: scope,
      first: first,
      second: second
    } do
      {:ok, view, _} = live(conn, ~p"/plans")
      view |> element("#plans-activate-#{second.id}") |> render_click()

      assert Enum.map(Plans.list_active_plans(scope), & &1.id) == [first.id, second.id]
      assert has_element?(view, "#plans-active-tag-#{second.id}")
      assert has_element?(view, "#plans-active-tag-#{first.id}")
      assert has_element?(view, "#plans-action-status")
    end

    test "activating three plans refuses the fourth with the limit notice", %{
      conn: conn,
      scope: scope,
      first: first,
      second: second
    } do
      third = plan_fixture(scope, name: "Charlie", active: false)
      fourth = plan_fixture(scope, name: "Delta", active: false)
      {:ok, view, _} = live(conn, ~p"/plans")

      view |> element("#plans-activate-#{second.id}") |> render_click()
      view |> element("#plans-activate-#{third.id}") |> render_click()

      for plan <- [first, second, third] do
        assert has_element?(view, "#plans-active-tag-#{plan.id}")
        assert has_element?(view, "#plans-deactivate-#{plan.id}")
        refute has_element?(view, "#plans-activate-#{plan.id}")
      end

      view |> element("#plans-activate-#{fourth.id}") |> render_click()

      max_active = Fretmonk.Entitlements.limit(scope, :active_plans)
      assert has_element?(view, "#active-plans-limit-notice", Integer.to_string(max_active))
      assert length(Plans.list_active_plans(scope)) == max_active
      refute has_element?(view, "#plans-active-tag-#{fourth.id}")
      assert has_element?(view, "#plans-activate-#{fourth.id}")

      view |> element("#plans-deactivate-#{first.id}") |> render_click()
      view |> element("#plans-activate-#{fourth.id}") |> render_click()

      assert Enum.sort(Enum.map(Plans.list_active_plans(scope), & &1.id)) ==
               Enum.sort([second.id, third.id, fourth.id])
    end

    test "Desativar leaves the other plans alone and may leave none active", %{
      conn: conn,
      scope: scope,
      first: first,
      second: second
    } do
      {:ok, view, _} = live(conn, ~p"/plans")
      view |> element("#plans-activate-#{second.id}") |> render_click()
      view |> element("#plans-deactivate-#{first.id}") |> render_click()

      assert Enum.map(Plans.list_active_plans(scope), & &1.id) == [second.id]
      refute has_element?(view, "#plans-active-tag-#{first.id}")
      assert has_element?(view, "#plans-action-status")

      view |> element("#plans-deactivate-#{second.id}") |> render_click()

      assert Plans.list_active_plans(scope) == []
      assert has_element?(view, "#plans-no-active-notice")
    end

    test "a foreign plan id cannot be deactivated", %{conn: conn, scope: scope, first: first} do
      other = scope_fixture()
      foreign = plan_fixture(other, name: "Foreign", active: true)
      {:ok, view, _} = live(conn, ~p"/plans")

      render_hook(view, "deactivate_plan", %{
        "plan_id" => foreign.id,
        "request_id" => Ecto.UUID.generate()
      })

      assert has_element?(view, "#flash-error")
      assert List.first(Plans.list_active_plans(scope)).id == first.id
      assert Plans.get_plan(other, foreign.id).active
    end

    test "a foreign plan id cannot be activated", %{conn: conn, scope: scope, first: first} do
      other = scope_fixture()
      foreign = plan_fixture(other, name: "Foreign", active: false)
      {:ok, view, _} = live(conn, ~p"/plans")

      render_hook(view, "activate_plan", %{
        "plan_id" => foreign.id,
        "request_id" => Ecto.UUID.generate()
      })

      assert has_element?(view, "#flash-error")
      assert List.first(Plans.list_active_plans(scope)).id == first.id
    end

    test "Novo plano creates a plan and opens it", %{conn: conn, scope: scope, first: first} do
      {:ok, view, _} = live(conn, ~p"/plans")
      view |> element("#plans-new") |> render_click()

      new = Enum.find(Plans.list_plans(scope), &(&1.id != first.id and &1.name != "Bravo"))
      assert_redirect(view, ~p"/plan/#{new.id}")
      assert List.first(Plans.list_active_plans(scope)).id == first.id
    end

    test "Novo plano at the limit shows the notice and creates nothing", %{
      conn: conn,
      scope: scope
    } do
      for n <- 3..Fretmonk.Entitlements.limit(Fretmonk.Entitlements.for_tier(:pro), :plans),
          do: plan_fixture(scope, name: "P#{n}", active: false)

      {:ok, view, _} = live(conn, ~p"/plans")
      view |> element("#plans-new") |> render_click()

      assert has_element?(view, "#plans-limit-notice", "100")
      assert length(Plans.list_plans(scope)) == 100
    end

    test "Duplicar adds the copy and opens its rename form", %{
      conn: conn,
      scope: scope,
      first: first
    } do
      {:ok, view, _} = live(conn, ~p"/plans")
      view |> element("#plans-duplicate-#{first.id}") |> render_click()

      copy = Enum.find(Plans.list_plans(scope), &(&1.id not in [first.id] and &1.name != "Bravo"))
      assert has_element?(view, "#plans-#{copy.id}")
      assert has_element?(view, "#plans-rename-form-#{copy.id}")
      assert has_element?(view, "#plans-rename-form-#{copy.id}-name[phx-hook]")
      refute copy.active

      view |> form("#plans-rename-form-#{copy.id}", plan: %{name: "Gig copy"}) |> render_submit()

      refute has_element?(view, "#plans-rename-form-#{copy.id}")
      assert "Gig copy" in plan_names(scope)
      assert Plans.get_plan(scope, first.id).active
    end

    test "Duplicar at the limit shows the notice and creates nothing", %{
      conn: conn,
      scope: scope,
      first: first
    } do
      for n <- 3..Fretmonk.Entitlements.limit(Fretmonk.Entitlements.for_tier(:pro), :plans),
          do: plan_fixture(scope, name: "P#{n}", active: false)

      {:ok, view, _} = live(conn, ~p"/plans")
      view |> element("#plans-duplicate-#{first.id}") |> render_click()

      assert has_element?(view, "#plans-limit-notice", "100")
      assert length(Plans.list_plans(scope)) == 100
    end

    test "Renomear validates inline, saves and re-sorts", %{
      conn: conn,
      scope: scope,
      second: second
    } do
      {:ok, view, _} = live(conn, ~p"/plans")
      view |> element("#plans-rename-#{second.id}") |> render_click()
      assert has_element?(view, "#plans-rename-form-#{second.id}")

      view |> form("#plans-rename-form-#{second.id}", plan: %{name: "   "}) |> render_change()
      assert has_element?(view, "#plans-rename-form-#{second.id}-error")

      view |> form("#plans-rename-form-#{second.id}", plan: %{name: "Zulu"}) |> render_submit()
      refute has_element?(view, "#plans-rename-form-#{second.id}")
      assert has_element?(view, "#plans-name-#{second.id}", "Zulu")
      assert plan_names(scope) == ["Alpha", "Zulu"]
    end

    test "Escape closes the rename form", %{conn: conn, second: second} do
      {:ok, view, _} = live(conn, ~p"/plans")
      view |> element("#plans-rename-#{second.id}") |> render_click()
      render_keydown(view, "close_plan_form", %{"key" => "Escape"})
      refute has_element?(view, "#plans-rename-form-#{second.id}")
    end

    test "an action on a plan deleted elsewhere is the not-found flow", %{
      conn: conn,
      scope: scope,
      first: first,
      second: second
    } do
      {:ok, view, _} = live(conn, ~p"/plans")
      {:ok, _} = Plans.delete_plan(scope, Ecto.UUID.generate(), second.id)

      view |> element("#plans-duplicate-#{second.id}") |> render_click()

      assert has_element?(view, "#flash-error")
      refute has_element?(view, "#plans-#{second.id}")
      assert has_element?(view, "#plans-#{first.id}")
    end
  end

  describe "delete" do
    setup %{scope: scope} do
      first = plan_fixture(scope, name: "Alpha", active: true)
      second = plan_fixture(scope, name: "Bravo", active: false)
      %{first: first, second: second}
    end

    test "the withdrawal sentence is added only for published rows", %{
      conn: conn,
      scope: scope,
      first: first
    } do
      published = Fretmonk.PublicationsFixtures.publishable_plan_fixture(scope)
      Fretmonk.PublicationsFixtures.publication_fixture(scope, published)
      sentence = Gettext.gettext(FretmonkWeb.Gettext, "plans.delete.withdraws_publication")

      {:ok, view, _} = live(conn, ~p"/plans")

      published_button = view |> element("#plans-delete-#{published.id}") |> render()
      plain_button = view |> element("#plans-delete-#{first.id}") |> render()

      assert published_button =~ "data-hint="
      assert published_button =~ sentence
      refute plain_button =~ sentence

      assert has_element?(
               view,
               "#plans-delete-#{published.id}[data-confirm-label*='#{sentence}']"
             )

      refute has_element?(view, "#plans-delete-#{first.id}[data-confirm-label*='#{sentence}']")
    end

    test "deleting an inactive plan keeps the active one", %{
      conn: conn,
      scope: scope,
      first: first,
      second: second
    } do
      {:ok, view, _} = live(conn, ~p"/plans")

      render_hook(view, "delete_plan", %{
        "plan_id" => second.id,
        "request_id" => Ecto.UUID.generate()
      })

      assert_reply(view, %{status: "deleted"})
      refute has_element?(view, "#plans-#{second.id}")
      assert List.first(Plans.list_active_plans(scope)).id == first.id
      refute has_element?(view, "#plans-no-active-notice")
    end

    test "deleting the active plan activates none and shows the notice", %{
      conn: conn,
      scope: scope,
      first: first,
      second: second
    } do
      {:ok, view, _} = live(conn, ~p"/plans")

      render_hook(view, "delete_plan", %{
        "plan_id" => first.id,
        "request_id" => Ecto.UUID.generate()
      })

      assert_reply(view, %{status: "deleted"})
      assert List.first(Plans.list_active_plans(scope)) == nil
      refute has_element?(view, "#plans-#{first.id}")
      assert has_element?(view, "#plans-#{second.id}")
      assert has_element?(view, "#plans-no-active-notice")
      refute has_element?(view, "#plans-active-tag-#{second.id}")
    end

    test "the active plan's armed label and hint carry the only-active note", %{
      conn: conn,
      first: first,
      second: second
    } do
      {:ok, view, _} = live(conn, ~p"/plans")
      note = Gettext.gettext(FretmonkWeb.Gettext, "plan.delete.only_active_note")

      first_button = view |> element("#plans-delete-#{first.id}") |> render()
      second_button = view |> element("#plans-delete-#{second.id}") |> render()

      assert first_button =~ note
      refute second_button =~ note
    end

    test "deleting the last plan shows the empty state", %{
      conn: conn,
      scope: scope,
      first: first,
      second: second
    } do
      {:ok, _} = Plans.delete_plan(scope, Ecto.UUID.generate(), second.id)
      {:ok, view, _} = live(conn, ~p"/plans")

      render_hook(view, "delete_plan", %{
        "plan_id" => first.id,
        "request_id" => Ecto.UUID.generate()
      })

      assert_reply(view, %{status: "deleted"})
      assert has_element?(view, "#plans-empty")
      assert has_element?(view, "#plans-empty-gallery[href='/gallery']")
      assert has_element?(view, "#plans-empty-scratch[phx-click='create_plan']")
      refute has_element?(view, "#plans-list")
      refute has_element?(view, "#plans-no-active-notice")
    end

    test "a plan already deleted elsewhere follows the not-found flow", %{
      conn: conn,
      scope: scope,
      second: second
    } do
      {:ok, view, _} = live(conn, ~p"/plans")
      {:ok, _} = Plans.delete_plan(scope, Ecto.UUID.generate(), second.id)

      render_hook(view, "delete_plan", %{
        "plan_id" => second.id,
        "request_id" => Ecto.UUID.generate()
      })

      assert_reply(view, %{status: "gone"})
      assert has_element?(view, "#flash-error")
      refute has_element?(view, "#plans-#{second.id}")
    end

    test "a foreign plan cannot be deleted", %{conn: conn} do
      other = scope_fixture()
      foreign = plan_fixture(other, name: "Foreign", active: false)
      {:ok, view, _} = live(conn, ~p"/plans")

      render_hook(view, "delete_plan", %{
        "plan_id" => foreign.id,
        "request_id" => Ecto.UUID.generate()
      })

      assert_reply(view, %{status: "gone"})
      assert Plans.get_plan(other, foreign.id)
    end
  end

  describe "without plans" do
    test "shows the empty state with both ways to start", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/plans")

      assert has_element?(view, "#plans-empty")
      assert has_element?(view, "#plans-empty-gallery")
      assert has_element?(view, "#plans-empty-scratch")
      refute has_element?(view, "#plans-no-active-notice")
    end

    test "Montar do zero creates the first plan, which becomes active", %{
      conn: conn,
      scope: scope
    } do
      {:ok, view, _} = live(conn, ~p"/plans")
      view |> element("#plans-empty-scratch") |> render_click()

      plan = List.first(Plans.list_active_plans(scope))
      assert plan
      assert_redirect(view, ~p"/plan/#{plan.id}")
    end
  end

  describe "publication tags" do
    test "tag published plans and flag unpublished changes", %{conn: conn, scope: scope} do
      published = Fretmonk.PublicationsFixtures.publishable_plan_fixture(scope)
      Fretmonk.PublicationsFixtures.publication_fixture(scope, published)
      plain = Fretmonk.PublicationsFixtures.publishable_plan_fixture(scope)

      {:ok, view, _} = live(conn, ~p"/plans")
      assert has_element?(view, "#plans-published-#{published.id}")
      refute has_element?(view, "#plans-unpublished-#{published.id}")
      refute has_element?(view, "#plans-published-#{plain.id}")

      block_fixture(scope, published, exercise_fixture(scope), %{day: 3})
      {:ok, view, _} = live(conn, ~p"/plans")
      assert has_element?(view, "#plans-unpublished-#{published.id}")
      refute has_element?(view, "#plans-unpublished-#{plain.id}")
    end

    test "tag a team-withdrawn plan only with the team tag", %{conn: conn, scope: scope} do
      plan = Fretmonk.PublicationsFixtures.publishable_plan_fixture(scope)
      publication = Fretmonk.PublicationsFixtures.publication_fixture(scope, plan)

      Fretmonk.Repo.update_all(
        from(p in Fretmonk.Publications.Publication, where: p.id == ^publication.id),
        set: [
          status: :withdrawn_by_team,
          team_prior_status: :published,
          withdrawn_at: DateTime.utc_now()
        ]
      )

      {:ok, view, _} = live(conn, ~p"/plans")
      assert has_element?(view, "#plans-team-withdrawn-#{plan.id}")
      refute has_element?(view, "#plans-published-#{plan.id}")
      refute has_element?(view, "#plans-unpublished-#{plan.id}")

      sentence = Gettext.gettext(FretmonkWeb.Gettext, "plans.delete.withdraws_publication")
      refute view |> element("#plans-delete-#{plan.id}") |> render() =~ sentence
    end
  end

  describe "delete notes by number of active plans (SC-008)" do
    @locales [{"en-US", "en"}, {"pt-BR", "pt_BR"}]

    defp delete_button(view, plan), do: view |> element("#plans-delete-#{plan.id}") |> render()

    defp note(locale, msgid),
      do:
        Gettext.with_locale(FretmonkWeb.Gettext, locale, fn ->
          Gettext.gettext(FretmonkWeb.Gettext, msgid)
        end)

    for {user_locale, gettext_locale} <- @locales do
      test "only active plan, other active plans and inactive plan (#{user_locale})", %{
        conn: conn,
        user: user,
        scope: scope
      } do
        {:ok, _} = Fretmonk.Accounts.update_locale(scope, unquote(user_locale))
        _ = user
        only = plan_fixture(scope, name: "Alpha", active: true)
        idle = plan_fixture(scope, name: "Bravo", active: false)
        only_note = note(unquote(gettext_locale), "plan.delete.only_active_note")
        other_note = note(unquote(gettext_locale), "plan.delete.other_active_note")

        {:ok, view, _} = live(conn, ~p"/plans")
        assert delete_button(view, only) =~ only_note
        refute delete_button(view, only) =~ other_note
        refute delete_button(view, idle) =~ only_note
        refute delete_button(view, idle) =~ other_note

        third = plan_fixture(scope, name: "Charlie", active: true)
        {:ok, view, _} = live(conn, ~p"/plans")
        assert delete_button(view, only) =~ other_note
        assert delete_button(view, third) =~ other_note
        refute delete_button(view, only) =~ only_note
        refute delete_button(view, idle) =~ other_note
      end
    end

    test "deleting one of several active plans keeps the others and shows no notice", %{
      conn: conn,
      scope: scope
    } do
      first = plan_fixture(scope, name: "Alpha", active: true)
      second = plan_fixture(scope, name: "Bravo", active: true)
      {:ok, view, _} = live(conn, ~p"/plans")

      render_hook(view, "delete_plan", %{
        "plan_id" => first.id,
        "request_id" => Ecto.UUID.generate()
      })

      assert_reply(view, %{status: "deleted"})
      assert Enum.map(Plans.list_active_plans(scope), & &1.id) == [second.id]
      refute has_element?(view, "#plans-no-active-notice")
    end
  end

  describe "plan order" do
    setup %{scope: scope} do
      alpha = plan_fixture(scope, name: "Alpha", active: true)
      zeta = plan_fixture(scope, name: "Zeta", active: true)
      %{alpha: alpha, zeta: zeta}
    end

    defp row_ids(view) do
      view
      |> render()
      |> LazyHTML.from_fragment()
      |> LazyHTML.query("#plans-list > li")
      |> Enum.flat_map(&LazyHTML.attribute(&1, "id"))
    end

    test "no move controls with fewer than two active plans", %{
      conn: conn,
      scope: scope,
      zeta: zeta
    } do
      {:ok, _} = Plans.deactivate_plan(scope, Ecto.UUID.generate(), zeta.id)
      {:ok, view, _} = live(conn, ~p"/plans")

      refute has_element?(view, "[id^='plans-move-up-']")
      refute has_element?(view, "[id^='plans-move-down-']")
    end

    test "the first Move up and the last Move down are aria-disabled", ctx do
      %{conn: conn, alpha: alpha, zeta: zeta} = ctx
      {:ok, view, _} = live(conn, ~p"/plans")

      assert has_element?(view, "#plans-move-up-#{alpha.id}[aria-disabled='true']")
      assert has_element?(view, "#plans-move-up-hint-#{alpha.id}")
      assert has_element?(view, "#plans-move-down-#{zeta.id}[aria-disabled='true']")
      refute has_element?(view, "#plans-move-down-#{alpha.id}[aria-disabled]")
      refute has_element?(view, "#plans-move-up-#{zeta.id}[aria-disabled]")
    end

    test "Move up reorders the rows, announces it and survives a reload", ctx do
      %{conn: conn, alpha: alpha, zeta: zeta} = ctx
      {:ok, view, _} = live(conn, ~p"/plans")
      assert row_ids(view) == ["plans-#{alpha.id}", "plans-#{zeta.id}"]

      view |> element("#plans-move-up-#{zeta.id}") |> render_click()

      assert_push_event(view, "plans:announce", %{text: text})
      assert text =~ "Zeta"
      assert row_ids(view) == ["plans-#{zeta.id}", "plans-#{alpha.id}"]

      {:ok, reloaded, _} = live(conn, ~p"/plans")
      assert row_ids(reloaded) == ["plans-#{zeta.id}", "plans-#{alpha.id}"]
    end

    test "a move of a plan deactivated meanwhile shows the stale notice", ctx do
      %{conn: conn, scope: scope, zeta: zeta} = ctx
      {:ok, view, _} = live(conn, ~p"/plans")
      {:ok, _} = Plans.deactivate_plan(scope, Ecto.UUID.generate(), zeta.id)

      render_click(view, "move_plan", %{
        "plan_id" => zeta.id,
        "direction" => "up",
        "request_id" => Ecto.UUID.generate()
      })

      assert has_element?(view, "#plans-action-status")
      refute has_element?(view, "#plans-move-up-#{zeta.id}")
    end

    test "a repeated request id moves once and an edge click changes nothing", ctx do
      %{conn: conn, scope: scope, alpha: alpha, zeta: zeta} = ctx
      {:ok, view, _} = live(conn, ~p"/plans")
      params = %{"plan_id" => zeta.id, "direction" => "up", "request_id" => Ecto.UUID.generate()}

      render_click(view, "move_plan", params)
      render_click(view, "move_plan", params)
      assert Enum.map(Plans.list_active_plans(scope), & &1.id) == [zeta.id, alpha.id]

      render_click(view, "move_plan", %{params | "request_id" => Ecto.UUID.generate()})
      assert Enum.map(Plans.list_active_plans(scope), & &1.id) == [zeta.id, alpha.id]
    end
  end

  describe "a request cannot claim another tier or limit (057, FR-012)" do
    defp stored_tier(user),
      do:
        Fretmonk.Repo.one!(
          from u in Fretmonk.Accounts.User, where: u.id == ^user.id, select: u.tier
        )

    defp set_stored_tier!(user, tier),
      do:
        Fretmonk.Repo.update_all(from(u in Fretmonk.Accounts.User, where: u.id == ^user.id),
          set: [tier: tier]
        )

    @forged %{
      "tier" => "free",
      "limit" => "0",
      "max_active_plans" => "0",
      "max_plans" => "0",
      "entitlements" => %{"tier" => "free", "active_plans" => "0"}
    }
    @forged_up %{
      "tier" => "pro",
      "limit" => "999",
      "max_active_plans" => "999",
      "max_plans" => "999",
      "entitlements" => %{"tier" => "pro", "active_plans" => "999"}
    }

    test "activating: a forged higher claim does not lift the refusal", %{
      conn: conn,
      scope: scope,
      user: user
    } do
      for n <- 1..3, do: plan_fixture(scope, name: "Active #{n}", active: true)
      fourth = plan_fixture(scope, name: "Fourth", active: false)
      {:ok, view, _} = live(conn, ~p"/plans")

      view |> element("#plans-activate-#{fourth.id}") |> render_click(@forged_up)

      assert has_element?(
               view,
               "#active-plans-limit-notice",
               Integer.to_string(Fretmonk.Entitlements.limit(scope, :active_plans))
             )

      assert length(Plans.list_active_plans(scope)) == 3
      assert stored_tier(user) == :pro
    end

    test "activating: a forged lower claim does not lock a Pro account", %{
      conn: conn,
      scope: scope,
      user: user
    } do
      plan_fixture(scope, name: "First", active: true)
      second = plan_fixture(scope, name: "Second", active: false)
      {:ok, view, _} = live(conn, ~p"/plans")

      view |> element("#plans-activate-#{second.id}") |> render_click(@forged)

      assert has_element?(view, "#plans-active-tag-#{second.id}")
      assert length(Plans.list_active_plans(scope)) == 2
      assert stored_tier(user) == :pro
    end

    test "activating: a stored Free account is bound by its own limit whatever it claims", %{
      conn: conn,
      scope: scope,
      user: user
    } do
      plan_fixture(scope, name: "First", active: true)
      second = plan_fixture(scope, name: "Second", active: false)
      set_stored_tier!(user, :free)
      {:ok, view, _} = live(conn, ~p"/plans")

      view |> element("#plans-activate-#{second.id}") |> render_click(@forged_up)

      free_max = Fretmonk.Entitlements.limit(Fretmonk.Entitlements.for_tier(:free), :active_plans)
      assert has_element?(view, "#active-plans-limit-notice", Integer.to_string(free_max))
      assert length(Plans.list_active_plans(scope)) == free_max
      assert stored_tier(user) == :free
    end

    test "creating: the stored tier decides, the claim is ignored", %{
      conn: conn,
      scope: scope,
      user: user
    } do
      for n <- 1..3, do: plan_fixture(scope, name: "Plan #{n}", active: false)
      {:ok, view, _} = live(conn, ~p"/plans")

      # Pro: a fourth plan is allowed even when the request claims Free.
      render_click(view, "create_plan", Map.put(@forged, "request_id", Ecto.UUID.generate()))
      assert length(Plans.list_plans(scope)) == 4

      set_stored_tier!(user, :free)
      {:ok, free_view, _} = live(conn, ~p"/plans")

      # Free: the fifth is refused even when the request claims Pro.
      render_click(
        free_view,
        "create_plan",
        Map.put(@forged_up, "request_id", Ecto.UUID.generate())
      )

      assert has_element?(free_view, "#plans-limit-notice")
      assert length(Plans.list_plans(scope)) == 4
      assert stored_tier(user) == :free
    end
  end

  describe "the Free plan limits explain themselves (068)" do
    import Fretmonk.FreeTierHelpers, only: [set_tier: 2, seed_plans: 3]

    setup %{scope: scope} do
      set_tier(scope, :free)
      max = Fretmonk.Entitlements.limit(Fretmonk.Entitlements.for_tier(:free), :plans)
      %{max: max}
    end

    test "create and duplicate at the limit show #plans-limit-notice, not a flash", %{
      conn: conn,
      scope: scope,
      max: max
    } do
      [first | _] = seed_plans(scope, max, active: 1)
      {:ok, view, _} = live(conn, ~p"/plans")
      refute has_element?(view, "#plans-limit-notice")

      view |> element("#plans-new") |> render_click()
      assert has_element?(view, "#plans-limit-notice", Integer.to_string(max))
      refute has_element?(view, "#flash-error")

      view |> element("#plans-duplicate-#{first.id}") |> render_click()
      assert has_element?(view, "#plans-limit-notice")
      refute has_element?(view, "#flash-error")
      assert length(Plans.list_plans(scope)) == max
    end

    test "a refused activation shows #active-plans-limit-notice with the deactivate hint", %{
      conn: conn,
      scope: scope,
      max: max
    } do
      [_active, second | _] = seed_plans(scope, max, active: 1)
      {:ok, view, _} = live(conn, ~p"/plans")

      view |> element("#plans-activate-#{second.id}") |> render_click()

      assert has_element?(view, "#active-plans-limit-notice")
      refute has_element?(view, "#flash-error")
      assert length(Plans.list_active_plans(scope)) == 1
    end

    test "Pro sees no notice", %{conn: conn, scope: scope, max: max} do
      seed_plans(scope, max, active: 1)
      set_tier(scope, :pro)
      {:ok, view, _} = live(conn, ~p"/plans")

      view |> element("#plans-new") |> render_click()

      {path, _flash} = assert_redirect(view)
      assert path =~ "/plan/"
      assert length(Plans.list_plans(scope)) == max + 1
    end
  end

  describe "read-only plans after a move to Free (068 US3)" do
    import Fretmonk.FreeTierHelpers, only: [set_tier: 2, seed_plans: 3]

    setup %{scope: scope} do
      max = Fretmonk.Entitlements.limit(Fretmonk.Entitlements.for_tier(:free), :plans)
      # The first plans are the least recently changed: read-only once the account is on Free.
      plans = seed_plans(scope, max + 2, active: 3)
      set_tier(scope, :free)
      %{plans: plans, max: max}
    end

    test "the Tag is on read-only plans only; rename is hidden there", %{
      conn: conn,
      plans: plans,
      max: max
    } do
      {:ok, view, _} = live(conn, ~p"/plans")
      {read_only, editable} = Enum.split(plans, 2)
      assert length(editable) == max

      for plan <- read_only do
        assert has_element?(view, "#plans-read-only-tag-#{plan.id}")
        refute has_element?(view, "#plans-rename-#{plan.id}")
        # Practice order, activation, delete and open stay.
        assert has_element?(view, "#plans-open-#{plan.id}")
        assert has_element?(view, "#plans-delete-#{plan.id}")
      end

      for plan <- editable do
        refute has_element?(view, "#plans-read-only-tag-#{plan.id}")
        assert has_element?(view, "#plans-rename-#{plan.id}")
      end
    end

    test "only the first stored-active plan shows active (effective set)", %{
      conn: conn,
      plans: [first | rest]
    } do
      {:ok, view, _} = live(conn, ~p"/plans")

      assert has_element?(view, "#plans-active-tag-#{first.id}")

      for plan <- Enum.take(rest, 2),
          do: refute(has_element?(view, "#plans-active-tag-#{plan.id}"))
    end

    test "Pro shows no Tag", %{conn: conn, scope: scope, plans: plans} do
      set_tier(scope, :pro)
      {:ok, view, _} = live(conn, ~p"/plans")

      for plan <- plans, do: refute(has_element?(view, "#plans-read-only-tag-#{plan.id}"))
    end
  end
end
