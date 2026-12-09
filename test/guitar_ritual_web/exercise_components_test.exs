defmodule GuitarRitualWeb.ExerciseComponentsTest do
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest

  alias GuitarRitualWeb.ExerciseComponents

  # contracts/ui-exercise-list.md § 3, ui-exercise-editor.md § 2

  defp doc(html), do: LazyHTML.from_fragment(html)
  defp attrs(doc, selector, name), do: doc |> LazyHTML.query(selector) |> LazyHTML.attribute(name)
  defp count(doc, selector), do: doc |> LazyHTML.query(selector) |> Enum.count()

  defp render(component, assigns), do: component |> render_component(assigns) |> doc()

  describe "category_chip/1 (toggle)" do
    test "is a button reporting its pressed state, with the dot beside the name" do
      doc =
        render(&ExerciseComponents.category_chip/1,
          category: :technique,
          id: "category-chip-technique",
          pressed: true,
          "phx-click": "filter_category",
          "phx-value-category": "technique"
        )

      assert attrs(doc, "button#category-chip-technique.chip", "type") == ["button"]
      assert attrs(doc, "button#category-chip-technique", "aria-pressed") == ["true"]
      assert attrs(doc, "button#category-chip-technique", "phx-click") == ["filter_category"]
      assert attrs(doc, "button#category-chip-technique", "phx-value-category") == ["technique"]
      assert attrs(doc, ".category-marker", "aria-hidden") == ["true"]
      assert doc |> LazyHTML.query(".category-name") |> LazyHTML.text() != ""
    end

    test "is not pressed by default" do
      doc = render(&ExerciseComponents.category_chip/1, category: :theory, id: "c")

      assert attrs(doc, "button#c", "aria-pressed") == ["false"]
    end

    test "the All chip has no dot" do
      doc = render(&ExerciseComponents.category_chip/1, id: "category-chip-all", pressed: true)

      assert attrs(doc, "button#category-chip-all", "aria-pressed") == ["true"]
      assert count(doc, ".category-marker") == 0
      assert doc |> LazyHTML.query(".category-name") |> LazyHTML.text() != ""
    end
  end

  describe "category_chip/1 (radio)" do
    test "is a label around a native radio, checked when selected" do
      doc =
        render(&ExerciseComponents.category_chip/1,
          category: :warm_up,
          variant: :radio,
          id: "exercise_category_warm_up",
          name: "exercise[category]",
          checked: true
        )

      assert count(doc, "label.chip.category-option") == 1
      assert attrs(doc, "input#exercise_category_warm_up", "type") == ["radio"]
      assert attrs(doc, "input#exercise_category_warm_up", "name") == ["exercise[category]"]
      assert attrs(doc, "input#exercise_category_warm_up", "value") == ["warm_up"]
      assert attrs(doc, "input#exercise_category_warm_up", "checked") == [""]
      assert attrs(doc, "input#exercise_category_warm_up", "aria-invalid") == []
      assert count(doc, ".category-marker") == 1
    end

    test "flags an invalid group on the input" do
      doc =
        render(&ExerciseComponents.category_chip/1,
          category: :theory,
          variant: :radio,
          id: "exercise_category_theory",
          name: "exercise[category]",
          invalid: true
        )

      assert attrs(doc, "input", "aria-invalid") == ["true"]
      assert attrs(doc, "input", "checked") == []
    end
  end

  describe "invitation/1 and template_view/1 links" do
    test "the invitation link is an outline button, never a primary one" do
      doc = render(&ExerciseComponents.invitation/1, new_path: "/exercises/new")

      assert count(doc, "a#invitation-new-exercise.outline-button") == 1
      assert count(doc, ".primary-button, .action-link") == 0
    end

    test "the template Customize link is an outline button" do
      template = %{
        name: "Spider walk",
        category: :technique,
        default_duration_minutes: 15,
        default_start_bpm: 60,
        default_target_bpm: 120,
        instructions: nil
      }

      doc =
        render(&ExerciseComponents.template_view/1,
          template: template,
          customize_path: "/exercises/new?template=1",
          back_path: "/exercises"
        )

      assert count(doc, "a#template-customize.outline-button") == 1
      assert attrs(doc, "a#template-customize", "href") == ["/exercises/new?template=1"]
    end
  end

  describe "exercise_row/1" do
    @exercise %GuitarRitual.Exercises.Exercise{
      id: 7,
      name: "<b>Spider</b>",
      category: :technique,
      default_duration_minutes: 15,
      default_start_bpm: 120,
      default_target_bpm: 96,
      clip_count: 0
    }

    defp row(exercise, extra \\ []) do
      render(
        &ExerciseComponents.exercise_row/1,
        [id: "exercises-#{exercise.id}", exercise: exercise, list_query: %{}] ++ extra
      )
    end

    test "an own row has four columns, Edit and the escaped name" do
      doc = row(@exercise)

      assert attrs(doc, "li#exercises-7", "data-origin") == ["own"]
      assert count(doc, ".exercise-row-col") == 4
      assert attrs(doc, "h2.exercise-row-name", "data-user-data") == [""]
      assert doc |> LazyHTML.query("h2.exercise-row-name") |> LazyHTML.text() =~ "<b>Spider</b>"
      assert count(doc, "h2 b") == 0
      assert attrs(doc, "a#edit-7.outline-button", "href") == ["/exercises/7"]
      assert count(doc, "#customize-7") == 0
      assert attrs(doc, ".category-marker", "aria-hidden") == ["true"]
    end

    test "defaults are shown as stored, so a descending range is possible" do
      doc = row(@exercise)

      assert doc |> LazyHTML.query(".exercise-row-defaults") |> LazyHTML.text() =~
               "15 min · 120→96 bpm"
    end

    test "material reads 'N vídeos' with clips and instructions only without" do
      assert row(@exercise) |> LazyHTML.query(".exercise-row-material") |> LazyHTML.text() =~
               "Só instruções"

      assert row(%{@exercise | clip_count: 3})
             |> LazyHTML.query(".exercise-row-material")
             |> LazyHTML.text() =~ "3 vídeos"
    end

    test "the links keep the list query" do
      doc = row(@exercise, list_query: %{"q" => "sp", "category" => "technique"})

      assert attrs(doc, "#edit-7", "href") == ["/exercises/7?category=technique&q=sp"]
    end

    test "a template row only offers Customize" do
      template = %{@exercise | team_key: "spider"}
      doc = row(template, list_query: %{"q" => "sp"})

      assert attrs(doc, "li#exercises-7", "data-origin") == ["template"]

      assert attrs(doc, "a#customize-7.outline-button", "href") == [
               "/exercises/new?q=sp&template=7"
             ]

      assert count(doc, "#edit-7") == 0
      assert count(doc, "#delete-7") == 0
    end
  end

  describe "stepper/1" do
    defp stepper_doc(value, errors \\ []) do
      field = %Phoenix.HTML.FormField{
        id: "exercise_default_duration_minutes",
        name: "exercise[default_duration_minutes]",
        field: :default_duration_minutes,
        value: value,
        errors: errors,
        form: %Phoenix.HTML.Form{}
      }

      render(&ExerciseComponents.stepper/1,
        id: "stepper-duration",
        field: field,
        label: "Duração padrão",
        unit: "min",
        min: 5,
        max: 120,
        step: 5
      )
    end

    test "wraps a native number input between labelled 44-point buttons" do
      doc = stepper_doc(15)

      assert attrs(doc, "#stepper-duration.stepper.well label", "for") ==
               ["exercise_default_duration_minutes"]

      input = "input#exercise_default_duration_minutes"
      assert attrs(doc, input, "type") == ["number"]
      assert attrs(doc, input, "min") == ["5"]
      assert attrs(doc, input, "max") == ["120"]
      assert attrs(doc, input, "step") == ["5"]
      assert attrs(doc, input, "value") == ["15"]

      assert attrs(doc, "#stepper-duration-decrease", "data-stepper-step") == ["-1"]
      assert attrs(doc, "#stepper-duration-increase", "data-stepper-step") == ["1"]
      assert attrs(doc, "#stepper-duration-decrease", "aria-label") == ["Diminuir Duração padrão"]
      assert attrs(doc, "#stepper-duration-increase", "aria-label") == ["Aumentar Duração padrão"]

      assert attrs(doc, "#stepper-duration-decrease", "aria-controls") ==
               ["exercise_default_duration_minutes"]

      assert doc |> LazyHTML.query(".stepper-unit") |> LazyHTML.text() == "min"
      assert count(doc, "#stepper-duration-decrease[disabled]") == 0
      assert count(doc, "#stepper-duration-increase[disabled]") == 0
    end

    test "disables − at the minimum and + at the maximum" do
      assert count(stepper_doc(5), "#stepper-duration-decrease[disabled]") == 1
      assert count(stepper_doc(120), "#stepper-duration-increase[disabled]") == 1
    end

    test "an error is announced below the field and marks it invalid" do
      doc = stepper_doc("", [{"exercise.error.duration_invalid", []}])

      assert attrs(doc, "input#exercise_default_duration_minutes", "aria-invalid") == ["true"]

      assert attrs(doc, "input#exercise_default_duration_minutes", "aria-describedby") ==
               ["exercise_default_duration_minutes_error"]

      assert count(doc, "p#exercise_default_duration_minutes_error.field-error") == 1
    end
  end

  describe "clip_row/1" do
    defp clip_doc(overrides \\ %{}) do
      clip =
        Map.merge(
          %{
            key: "k1",
            video_id: "dQw4w9WgXcQ",
            start_seconds: 135,
            end_seconds: 220,
            name: "Solo",
            loop: false,
            status: :pending,
            title: nil
          },
          overrides
        )

      render(&ExerciseComponents.clip_row/1, %{clip: clip, index: 0})
    end

    test "has a decorative lazy thumbnail over a placeholder, for every status" do
      for status <- [:pending, :available, :unavailable] do
        doc = clip_doc(%{status: status})

        assert count(
                 doc,
                 "span.clip-thumb img[alt=''][loading='lazy'][referrerpolicy='no-referrer']"
               ) == 1
      end
    end

    test "shows the range and the link to the video" do
      doc = clip_doc()
      assert count(doc, ".clip-interval") == 1
      assert count(doc, ".clip-duration") == 1

      assert attrs(doc, "a#clip-link-k1", "href") == [
               "https://www.youtube.com/watch?v=dQw4w9WgXcQ"
             ]

      assert attrs(doc, "a#clip-link-k1", "target") == ["_blank"]
      assert attrs(doc, "a#clip-link-k1", "rel") == ["noopener noreferrer"]

      assert doc |> LazyHTML.query("a#clip-link-k1") |> LazyHTML.text() =~
               "youtube.com/watch?v=dQw4w9WgXcQ"
    end

    test "the loop chip reports the draft and the hidden input carries it" do
      doc = clip_doc()
      assert attrs(doc, "button#clip-loop-k1.chip", "aria-pressed") == ["false"]
      assert attrs(doc, "button#clip-loop-k1", "phx-click") == ["toggle_clip_loop"]
      assert attrs(doc, "input[name='exercise[clips][0][loop]']", "value") == ["false"]

      doc = clip_doc(%{loop: true})
      assert attrs(doc, "button#clip-loop-k1", "aria-pressed") == ["true"]
      assert attrs(doc, "input[name='exercise[clips][0][loop]']", "value") == ["true"]
    end

    test "the remove button is named after the clip and there is no per-row preview" do
      doc = clip_doc()
      assert attrs(doc, "button#clip-remove-k1", "aria-label") |> hd() =~ "Solo"
      assert count(doc, "[data-clip-preview]") == 0
    end
  end

  describe "two_press_delete_button/1" do
    test "uses the destructive pill style, never the neutral outline" do
      doc =
        render(&ExerciseComponents.two_press_delete_button/1,
          id: "delete-1",
          exercise: %{id: 1, name: "Escalas"}
        )

      assert attrs(doc, "button#delete-1.delete-button.block-action-danger", "type") == ["button"]
      assert count(doc, "button#delete-1.outline-button") == 0
    end
  end
end
