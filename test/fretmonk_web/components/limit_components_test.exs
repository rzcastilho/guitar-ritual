defmodule FretmonkWeb.LimitComponentsTest do
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest

  alias Fretmonk.Entitlements
  alias FretmonkWeb.LimitComponents

  # contracts/ui-limits.md: `<.limit_notice>` and the read-only Tag (FR-005, FR-020, SC-002)

  @locales ["en", "pt_BR"]

  # kind => the Entitlements key its number is read from
  @kinds %{
    exercises: :exercises,
    plans: :plans,
    active_plans: :active_plans,
    clips: :clips_per_exercise,
    tablatures: :tablatures_per_exercise,
    read_only_plan: :plans,
    read_only_exercise: :exercises,
    history: :history_weeks
  }

  defp free_limit(kind),
    do: Entitlements.limit(Entitlements.for_tier(:free), Map.fetch!(@kinds, kind))

  defp notice(kind, locale, limit, count \\ nil) do
    Gettext.with_locale(FretmonkWeb.Gettext, locale, fn ->
      render_component(&LimitComponents.limit_notice/1,
        id: "test-notice",
        kind: kind,
        limit: limit,
        count: count
      )
    end)
    |> LazyHTML.from_fragment()
  end

  defp text(doc), do: doc |> LazyHTML.text() |> String.replace(~r/\s+/, " ") |> String.trim()

  for kind <- Map.keys(@kinds), locale <- @locales do
    describe "kind #{kind} in #{locale}" do
      test "is a focusable alert that names the limit, what to do and what Pro does" do
        limit = free_limit(unquote(kind))
        doc = notice(unquote(kind), unquote(locale), limit, limit + 2)

        assert LazyHTML.query(doc, "#test-notice[role=alert][tabindex='-1']") |> Enum.count() == 1
        assert LazyHTML.query(doc, "#test-notice .notice-icon") |> Enum.count() == 1
        assert LazyHTML.query(doc, "#test-notice .notice-title") |> Enum.count() == 1

        lead = doc |> LazyHTML.query(".notice-title") |> text()
        assert lead =~ to_string(limit)

        # lead phrase, then a what-to-do line, then the Pro line
        full = text(doc)
        assert String.length(full) > String.length(lead) + 20

        pro =
          Gettext.with_locale(FretmonkWeb.Gettext, unquote(locale), fn ->
            Gettext.dgettext(FretmonkWeb.Gettext, "limits", "limits.pro_raises")
          end)

        assert String.ends_with?(full, pro)
      end

      test "has no price and no purchase element" do
        limit = free_limit(unquote(kind))
        doc = notice(unquote(kind), unquote(locale), limit, limit)

        assert LazyHTML.query(doc, "a, button, form, input") |> Enum.count() == 0
        refute text(doc) =~ ~r/R\$|\$|€|£|\d+[.,]\d{2}\b/
      end
    end
  end

  describe "accessibility (Principle V)" do
    for kind <- Map.keys(@kinds) do
      test "#{kind}: announced and focusable, with an icon and text, not colour alone" do
        limit = free_limit(unquote(kind))
        doc = notice(unquote(kind), "en", limit, limit)

        assert LazyHTML.query(doc, "#test-notice[role=alert][tabindex='-1']") |> Enum.count() == 1
        # the focus moves to the notice as soon as it appears
        assert LazyHTML.query(doc, "#test-notice[phx-mounted]") |> Enum.count() == 1
        # an icon next to words that say what happened
        assert LazyHTML.query(doc, "#test-notice svg, #test-notice .notice-icon") |> Enum.count() >=
                 1

        assert doc |> LazyHTML.query(".notice-title") |> text() != ""
        assert text(doc) =~ ~r/\p{L}{3,}/u
      end
    end

    test "the read-only Tag says so in words" do
      doc =
        render_component(&LimitComponents.read_only_tag/1, id: "tag")
        |> LazyHTML.from_fragment()

      assert doc |> LazyHTML.query("#tag.tag") |> text() =~ ~r/\p{L}{3,}/u
    end

    test "no template hand-rolls a limit notice: the focus move lives in <.limit_notice>" do
      # `phx-mounted` and `role="alert"` are in the component; markup that copies its class
      # elsewhere would lose the focus move.
      component = Path.join(["lib", "fretmonk_web", "components", "limit_components.ex"])

      copies =
        for path <- Path.wildcard("lib/fretmonk_web/**/*.{ex,heex}"),
            path != component,
            File.read!(path) =~ ~r/class=[^>]*\blimit-notice\b/,
            do: path

      assert copies == []
    end
  end

  describe "singular and plural" do
    test "a limit of one reads singular, more than one reads plural" do
      assert text(notice(:plans, "en", 1)) =~ "1 plan."
      assert text(notice(:plans, "en", 3)) =~ "3 plans."
      assert text(notice(:exercises, "en", 1)) =~ "1 exercise of"
      assert text(notice(:exercises, "en", 30)) =~ "30 exercises of"
      assert text(notice(:plans, "pt_BR", 1)) =~ "1 plano."
      assert text(notice(:plans, "pt_BR", 3)) =~ "3 planos."
    end

    test "the delete line counts what must go to make room for one more (R-12)" do
      assert text(notice(:exercises, "en", 30, 30)) =~ "Delete 1 to make room"
      assert text(notice(:exercises, "en", 30, 33)) =~ "Delete 4 to make room"
      assert text(notice(:plans, "pt_BR", 3, 5)) =~ "Exclua 3 para abrir espaço"
    end

    test "without a count the notice asks for one deletion" do
      assert text(notice(:plans, "en", 3)) =~ "Delete 1 to make room"
    end
  end

  # Feature 069: `<.pro_notice>` for a refused write of Pro material (FR-004, FR-010, FR-020)
  describe "pro_notice/1" do
    @parts [:audio, :region, :caged, :drawing, :note_reader]

    defp pro_notice(part, locale) do
      Gettext.with_locale(FretmonkWeb.Gettext, locale, fn ->
        render_component(&LimitComponents.pro_notice/1, id: "pro-test-notice", part: part)
      end)
      |> LazyHTML.from_fragment()
    end

    defp pro_text(key, locale) do
      Gettext.with_locale(FretmonkWeb.Gettext, locale, fn ->
        Gettext.dgettext(FretmonkWeb.Gettext, "pro", key)
      end)
    end

    for part <- @parts, locale <- @locales do
      test "#{part} in #{locale}: names the part, says what to do, announces itself" do
        doc = pro_notice(unquote(part), unquote(locale))

        assert LazyHTML.query(doc, "#pro-test-notice[role=alert][tabindex='-1'][phx-mounted]")
               |> Enum.count() == 1

        assert LazyHTML.query(doc, "#pro-test-notice .notice-icon") |> Enum.count() == 1

        lead = doc |> LazyHTML.query(".notice-title") |> text()
        what_to_do = pro_text("pro.error.what_to_do", unquote(locale))

        key =
          "pro.error." <>
            if(unquote(part) == :note_reader, do: "note_reader", else: "#{unquote(part)}_changed")

        assert lead == pro_text(key, unquote(locale))
        assert lead != key
        assert what_to_do != "pro.error.what_to_do"
        assert String.ends_with?(text(doc), what_to_do)
      end

      test "#{part} in #{locale}: no price and no purchase element" do
        doc = pro_notice(unquote(part), unquote(locale))

        assert LazyHTML.query(doc, "a, button, form, input") |> Enum.count() == 0
        refute text(doc) =~ ~r/R\$|\$|€|£|\d+[.,]\d{2}\b/
      end
    end

    test "the catalog of the two languages is filled for every refusal key" do
      for locale <- @locales,
          key <-
            ~w(audio_changed region_changed caged_changed drawing_changed note_reader what_to_do) do
        full = "pro.error." <> key
        assert pro_text(full, locale) not in ["", full]
      end

      assert pro_text("pro.error.what_to_do", "en") == "Remove it, or keep it as it was."
      assert pro_text("pro.error.what_to_do", "pt_BR") == "Remova ou mantenha como estava."
    end
  end

  describe "read_only_tag/1" do
    for locale <- @locales do
      test "renders a Tag with the id in #{locale}" do
        doc =
          Gettext.with_locale(FretmonkWeb.Gettext, unquote(locale), fn ->
            render_component(&LimitComponents.read_only_tag/1, id: "plan-1-read-only")
          end)
          |> LazyHTML.from_fragment()

        assert LazyHTML.query(doc, "#plan-1-read-only.tag") |> Enum.count() == 1
        assert doc |> LazyHTML.text() |> String.trim() != ""
      end
    end
  end
end
