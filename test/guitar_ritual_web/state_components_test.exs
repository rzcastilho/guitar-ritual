defmodule GuitarRitualWeb.StateComponentsTest do
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest

  alias GuitarRitualWeb.StateComponents

  # contracts/ui-states.md §§ 1, 2, 4

  defp doc(html), do: LazyHTML.from_fragment(html)
  defp count(doc, selector), do: doc |> LazyHTML.query(selector) |> Enum.count()
  defp attrs(doc, selector, name), do: doc |> LazyHTML.query(selector) |> LazyHTML.attribute(name)

  describe "list_skeleton/1" do
    test "renders the requested rows hidden from assistive technology" do
      doc = doc(render_component(&StateComponents.list_skeleton/1, rows: 6))

      assert attrs(doc, ".skeleton", "aria-hidden") == ["true"]
      assert count(doc, ".skeleton-row") == 6
      assert count(doc, ".skeleton-row .skeleton-dot") == 6
      assert count(doc, ".skeleton-row .skeleton-bar") == 12
      assert count(doc, ".skeleton-bar-sm") == 6
    end

    test "varies the bar widths between rows" do
      doc = doc(render_component(&StateComponents.list_skeleton/1, rows: 3))

      widths =
        doc
        |> LazyHTML.query(".skeleton-bar:not(.skeleton-bar-sm)")
        |> LazyHTML.attribute("style")

      assert length(Enum.uniq(widths)) == 3
    end
  end

  describe "load_failed/1" do
    test "renders the ids, title, text and retry button of the screen" do
      doc =
        doc(
          render_component(&StateComponents.load_failed/1,
            screen: "exercises",
            title: "Couldn't load your exercises.",
            retry: "retry_load"
          )
        )

      assert count(doc, "#exercises-load-failed.load-failed") == 1

      assert LazyHTML.text(LazyHTML.query(doc, ".load-failed-title")) ==
               "Couldn't load your exercises."

      assert attrs(doc, ".load-failed-title", "tabindex") == ["-1"]
      assert LazyHTML.text(LazyHTML.query(doc, ".load-failed-text")) != ""
      assert attrs(doc, "#exercises-load-retry", "type") == ["button"]
      assert attrs(doc, "#exercises-load-retry", "phx-click") == ["retry_load"]
      assert attrs(doc, "#exercises-load-retry", "class") == ["secondary-button"]
      assert String.trim(LazyHTML.text(LazyHTML.query(doc, "#exercises-load-retry"))) != ""
    end
  end

  describe "offline_banner/1" do
    test "renders hidden with empty text slots and the context" do
      doc = doc(render_component(&StateComponents.offline_banner/1, context: :plan))

      assert attrs(doc, "#offline-banner", "data-offline-context") == ["plan"]
      assert attrs(doc, "#offline-banner", "role") == ["status"]
      assert attrs(doc, "#offline-banner", "aria-live") == ["polite"]
      assert attrs(doc, "#offline-banner", "phx-update") == ["ignore"]
      assert attrs(doc, "#offline-banner", "hidden") == [""]
      assert attrs(doc, "#offline-pending", "hidden") == [""]
      assert count(doc, "#offline-banner .offline-banner-icon[aria-hidden=true]") == 1
      assert LazyHTML.text(LazyHTML.query(doc, ".offline-banner-title")) == ""
      assert LazyHTML.text(LazyHTML.query(doc, ".offline-banner-detail")) == ""
      assert LazyHTML.text(LazyHTML.query(doc, "#offline-pending")) == ""
    end

    test "defaults to the general context" do
      doc = doc(render_component(&StateComponents.offline_banner/1, %{}))
      assert attrs(doc, "#offline-banner", "data-offline-context") == ["general"]
    end
  end

  describe "notice/1" do
    defp notice(kind, extra \\ []) do
      render_component(
        &StateComponents.notice/1,
        [
          id: "n",
          kind: kind,
          title: [%{__slot__: :title, inner_block: fn _, _ -> "Title." end}],
          inner_block: [%{__slot__: :inner_block, inner_block: fn _, _ -> "Body text" end}]
        ] ++ extra
      )
      |> doc()
    end

    test "info has its class, no icon and a strong title" do
      doc = notice(:info)

      assert attrs(doc, "#n", "class") == ["notice notice-info"]
      assert count(doc, ".notice-icon") == 0
      assert LazyHTML.text(LazyHTML.query(doc, "p.notice-body strong.notice-title")) == "Title."
    end

    test "neutral shows the circled info icon hidden from assistive technology" do
      doc = notice(:neutral)

      assert attrs(doc, "#n", "class") == ["notice notice-neutral"]
      assert count(doc, ".hero-information-circle.notice-icon[aria-hidden=true]") == 1
      assert count(doc, "strong.notice-title") == 1
    end

    test "error shows the triangle icon hidden from assistive technology" do
      doc = notice(:error)

      assert attrs(doc, "#n", "class") == ["notice notice-error"]
      assert count(doc, ".hero-exclamation-triangle.notice-icon[aria-hidden=true]") == 1
    end

    test "hidden keeps the element in the DOM with the hidden attribute" do
      assert attrs(notice(:info, hidden: true), "#n", "hidden") == [""]
      assert attrs(notice(:info), "#n", "hidden") == []
    end
  end
end
