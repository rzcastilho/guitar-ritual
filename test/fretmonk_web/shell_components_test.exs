defmodule FretmonkWeb.ShellComponentsTest do
  use FretmonkWeb.ConnCase, async: false

  import Phoenix.Component
  import Phoenix.LiveViewTest

  alias FretmonkWeb.ShellComponents

  # contracts/ui-shell.md §§ 2.1, 2.2, 4

  defp doc(html), do: LazyHTML.from_fragment(html)
  defp attrs(doc, selector, name), do: doc |> LazyHTML.query(selector) |> LazyHTML.attribute(name)

  describe "brand_lockup/1" do
    test "link mode leads to /plan and names itself by the wordmark only" do
      html = render_component(&ShellComponents.brand_lockup/1, mode: :link)
      doc = doc(html)

      assert attrs(doc, "a#brand-lockup", "href") == ["/plan"]
      assert attrs(doc, "a#brand-lockup svg", "aria-hidden") == ["true"]

      assert doc |> LazyHTML.query("a#brand-lockup .brand-wordmark") |> LazyHTML.text() ==
               "Fretmonk"
    end

    test "text mode is neither a link nor focusable" do
      html = render_component(&ShellComponents.brand_lockup/1, mode: :text)
      doc = doc(html)

      assert LazyHTML.query(doc, "span#brand-lockup") |> Enum.count() == 1
      assert LazyHTML.query(doc, "a") |> Enum.count() == 0
      assert attrs(doc, "#brand-lockup", "href") == []
      assert attrs(doc, "#brand-lockup", "tabindex") == []
      assert attrs(doc, "#brand-lockup svg", "aria-hidden") == ["true"]
    end
  end

  describe "main_nav/1" do
    test "lists the destinations in order" do
      doc = doc(render_component(&ShellComponents.main_nav/1, current: :plan))

      assert attrs(doc, "#main-nav a", "href") == [
               "/plan",
               "/practice",
               "/exercises",
               "/gallery",
               "/progress"
             ]

      assert attrs(doc, "#main-nav a", "id") == [
               "nav-plan",
               "nav-practice",
               "nav-exercises",
               "nav-gallery",
               "nav-progress"
             ]
    end

    for current <- [:plan, :practice, :exercises, :gallery, :progress] do
      test "marks only #{current} as current" do
        doc = doc(render_component(&ShellComponents.main_nav/1, current: unquote(current)))

        assert attrs(doc, "[aria-current]", "id") == ["nav-#{unquote(current)}"]
        assert attrs(doc, "[aria-current]", "aria-current") == ["page"]
        assert attrs(doc, ".nav-item-current", "id") == ["nav-#{unquote(current)}"]
      end
    end

    test "marks nothing without a current destination" do
      doc = doc(render_component(&ShellComponents.main_nav/1, current: nil))
      assert attrs(doc, "[aria-current]", "id") == []
    end
  end

  describe "initials/1" do
    test "takes the first and last word, upcased" do
      assert ShellComponents.initials("Ana Souza") == "AS"
      assert ShellComponents.initials("ana maria souza") == "AS"
      assert ShellComponents.initials("Ana") == "A"
      assert ShellComponents.initials("  Élio   Ñandú ") == "ÉÑ"
    end

    test "is nil for a blank or missing name" do
      assert ShellComponents.initials("") == nil
      assert ShellComponents.initials("   ") == nil
      assert ShellComponents.initials(nil) == nil
    end
  end

  describe "avatar/1" do
    test "wraps the avatar in a hooked frame and keeps initials beside the photo" do
      doc =
        doc(
          render_component(&ShellComponents.avatar/1,
            id: "av",
            user: %{photo_url: "https://example.test/p.png", name: "Ana Souza"}
          )
        )

      assert attrs(doc, "span#av-frame.avatar-frame", "phx-hook") == ["AvatarFallback"]
      assert attrs(doc, "span#av-frame", "phx-update") == ["ignore"]
      assert attrs(doc, "#av-frame img#av", "src") == ["https://example.test/p.png"]
      assert attrs(doc, "#av-frame span#av-initials", "aria-hidden") == ["true"]
      assert attrs(doc, "#av-initials", "hidden") == [""]
      assert attrs(doc, "#av-initials", "data-initials") == ["AS"]
    end

    test "shows the initials directly when there is no photo" do
      doc =
        doc(
          render_component(&ShellComponents.avatar/1,
            id: "av",
            placeholder_id: "av-placeholder",
            user: %{photo_url: nil, name: "Ana Souza"}
          )
        )

      assert attrs(doc, "#av-initials", "hidden") == []
      assert LazyHTML.query(doc, "img") |> Enum.count() == 0
      assert LazyHTML.query(doc, ".avatar-placeholder") |> Enum.count() == 0
    end

    test "renders the photo as a decorative image" do
      doc =
        doc(
          render_component(&ShellComponents.avatar/1,
            id: "av",
            user: %{photo_url: "https://example.test/p.png"}
          )
        )

      assert attrs(doc, "img#av", "src") == ["https://example.test/p.png"]
      assert attrs(doc, "img#av", "alt") == [""]
      assert LazyHTML.query(doc, ".avatar-placeholder") |> Enum.count() == 0
    end

    test "renders a person placeholder without a photo" do
      doc =
        doc(
          render_component(&ShellComponents.avatar/1,
            id: "av",
            placeholder_id: "av-placeholder",
            user: %{photo_url: nil}
          )
        )

      assert attrs(doc, "#av-placeholder", "aria-hidden") == ["true"]
      assert LazyHTML.query(doc, "#av-placeholder .hero-user") |> Enum.count() == 1
      assert LazyHTML.query(doc, "img") |> Enum.count() == 0
    end
  end

  describe "page_header/1" do
    test "renders title, subtitle and aside" do
      assigns = %{}

      html =
        rendered_to_string(~H"""
        <ShellComponents.page_header id="demo-header">
          <:title>
            <h1 id="demo-heading">Title</h1>
          </:title>
          <:subtitle>Sub</:subtitle>
          <:aside><span id="demo-aside">Aside</span></:aside>
        </ShellComponents.page_header>
        """)

      doc = doc(html)

      assert LazyHTML.query(doc, "#demo-header .page-header-main #demo-heading") |> Enum.count() ==
               1

      assert LazyHTML.query(doc, "#demo-header .page-header-subtitle") |> LazyHTML.text() =~ "Sub"

      assert LazyHTML.query(doc, "#demo-header .page-header-aside #demo-aside") |> Enum.count() ==
               1
    end

    test "keeps an empty aside wrapper and no subtitle when the slots are absent" do
      assigns = %{}

      html =
        rendered_to_string(~H"""
        <ShellComponents.page_header id="demo-header">
          <:title>
            <h1>Title</h1>
          </:title>
        </ShellComponents.page_header>
        """)

      doc = doc(html)
      assert LazyHTML.query(doc, ".page-header-aside") |> Enum.count() == 1
      assert doc |> LazyHTML.query(".page-header-aside") |> LazyHTML.text() |> String.trim() == ""
      assert LazyHTML.query(doc, ".page-header-subtitle") |> Enum.count() == 0
    end
  end

  describe "offline banner placement" do
    import Phoenix.LiveViewTest, only: [rendered_to_string: 1]

    alias FretmonkWeb.Layouts

    # The account menu reads the account's sign-in methods (067), so the user is a stored one.
    defp frame_html(destination) do
      assigns = %{
        scope: %Fretmonk.Accounts.Scope{user: user_with_methods(:google)},
        destination: destination
      }

      rendered_to_string(~H"""
      <Layouts.frame current_scope={@scope} current_destination={@destination}>content</Layouts.frame>
      """)
    end

    defp public_html do
      assigns = %{}
      rendered_to_string(~H"<Layouts.public>content</Layouts.public>")
    end

    test "frame renders the banner right after the top bar" do
      doc = doc(frame_html(:plan))
      assert LazyHTML.query(doc, "#top-bar + #offline-banner") |> Enum.count() == 1
    end

    test "public renders the banner right after the top bar" do
      doc = doc(public_html())
      assert LazyHTML.query(doc, "#top-bar + #offline-banner") |> Enum.count() == 1
      assert attrs(doc, "#offline-banner", "data-offline-context") == ["general"]
    end

    test "the context follows the destination" do
      assert attrs(doc(frame_html(:plan)), "#offline-banner", "data-offline-context") == ["plan"]

      assert attrs(doc(frame_html(:practice)), "#offline-banner", "data-offline-context") ==
               ["practice"]

      assert attrs(doc(frame_html(:exercises)), "#offline-banner", "data-offline-context") ==
               ["general"]
    end

    test "the root layout has no #offline-indicator and keeps #server-error" do
      root = File.read!("lib/fretmonk_web/components/layouts/root.html.heex")
      refute root =~ "offline-indicator"
      assert root =~ ~s(id="server-error")
    end
  end

  describe "account_menu/1 links" do
    test "Reminders comes after the session-end animation control, then Sign-in methods, then the install entry" do
      scope = %Fretmonk.Accounts.Scope{user: user_with_methods(:google, name: "A")}

      doc = doc(render_component(&FretmonkWeb.AccountMenu.account_menu/1, current_scope: scope))

      ids =
        doc
        |> LazyHTML.query("#account-menu-panel [id]")
        |> LazyHTML.attribute("id")

      reminders = Enum.find_index(ids, &(&1 == "account-reminders-link"))
      assert reminders
      assert Enum.find_index(ids, &(&1 == "session-end-animation-preference")) < reminders
      assert Enum.at(ids, reminders + 1) == "account-sign-in-methods-link"
      assert Enum.at(ids, reminders + 2) == "account-install"
      assert Enum.find_index(ids, &(&1 == "account-export-link")) > reminders
    end
  end

  describe "account_menu/1 Fretmonk Pro link (spec 070, FR-017)" do
    defp menu_doc do
      scope = %Fretmonk.Accounts.Scope{user: user_with_methods(:google, name: "A")}
      doc(render_component(&FretmonkWeb.AccountMenu.account_menu/1, current_scope: scope))
    end

    defp link_hrefs(doc),
      do: doc |> LazyHTML.query("#account-menu-panel a") |> LazyHTML.attribute("href")

    test "is absent while sales are closed, and nothing else in the menu changes" do
      Fretmonk.Billing.Sales.put(false, "test")
      doc = menu_doc()

      assert doc |> LazyHTML.query("#account-menu-pro") |> Enum.count() == 0
      refute "/account/pro" in link_hrefs(doc)
      refute LazyHTML.text(doc) =~ ~r/Pro\b|(\$|R\$)\s*\d/
    end

    test "is present and links to the plans page once sales are open, with no banner or price" do
      Fretmonk.Billing.Sales.put(false, "test")
      closed_links = link_hrefs(menu_doc())

      Fretmonk.Billing.Sales.put(true, "test")
      doc = menu_doc()

      assert doc |> LazyHTML.query("#account-menu-pro") |> LazyHTML.attribute("href") ==
               ["/account/pro"]

      assert link_hrefs(doc) -- closed_links == ["/account/pro"]
      assert doc |> LazyHTML.query("#account-menu-pro") |> LazyHTML.text() =~ "Pro"
      refute LazyHTML.text(doc) =~ ~r/(\$|R\$)\s*\d/

      assert doc |> LazyHTML.query("#account-menu-panel [role=alert], .banner") |> Enum.count() ==
               0
    end
  end

  describe "account_menu/1 Subscription link (spec 071, FR-001)" do
    defp member_menu(user) do
      doc(
        render_component(&FretmonkWeb.AccountMenu.account_menu/1,
          current_scope: %Fretmonk.Accounts.Scope{user: user}
        )
      )
    end

    setup do
      %{user: Fretmonk.AccountsFixtures.user_with_methods(:google, name: "A")}
    end

    test "an account that ever paid sees Subscription, not the Pro link, sales open or closed",
         %{user: user} do
      Fretmonk.SubscriptionFixtures.card_account!(user)

      for open? <- [true, false] do
        Fretmonk.Billing.Sales.put(open?, "test")
        doc = member_menu(user)

        assert attrs(doc, "#account-menu-subscription", "href") == ["/account/subscription"]
        assert doc |> LazyHTML.query("#account-menu-pro") |> Enum.count() == 0
      end
    end

    test "a never-paid account sees the Pro link while sales are open", %{user: user} do
      Fretmonk.Billing.Sales.put(true, "test")
      doc = member_menu(user)

      assert attrs(doc, "#account-menu-pro", "href") == ["/account/pro"]
      assert doc |> LazyHTML.query("#account-menu-subscription") |> Enum.count() == 0
    end

    test "a never-paid account sees neither while sales are closed", %{user: user} do
      Fretmonk.Billing.Sales.put(false, "test")
      doc = member_menu(user)

      assert doc |> LazyHTML.query("#account-menu-pro") |> Enum.count() == 0
      assert doc |> LazyHTML.query("#account-menu-subscription") |> Enum.count() == 0
    end
  end
end
