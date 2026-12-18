defmodule FretmonkWeb.ExerciseComponentsTest do
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest

  alias FretmonkWeb.ExerciseComponents

  # contracts/ui-exercise-list.md § 3, ui-exercise-editor.md § 2

  defp doc(html), do: LazyHTML.from_fragment(html)
  defp attrs(doc, selector, name), do: doc |> LazyHTML.query(selector) |> LazyHTML.attribute(name)
  defp count(doc, selector), do: doc |> LazyHTML.query(selector) |> Enum.count()

  defp render(component, assigns), do: component |> render_component(assigns) |> doc()

  describe "design-system classes only (R-05)" do
    @utility ~r/^((flex|grid|block|inline|hidden)$|p[xytrbl]?-|m[xytrbl]?-|gap-|space-|w-|h-|min-|max-|text-|bg-|border|rounded|shadow|font-|items-|justify-|opacity-|transition|duration-|hover:|focus:|sm:|md:|lg:)/

    test "no Tailwind utility class remains in exercise component markup" do
      docs = [
        render(&ExerciseComponents.category_chip/1,
          category: :technique,
          id: "c1",
          pressed: true
        ),
        render(&ExerciseComponents.category_chip/1, id: "c2"),
        render(&ExerciseComponents.category_badge/1, category: :theory),
        render(&ExerciseComponents.category_chip/1,
          category: :theory,
          variant: :radio,
          name: "exercise[category]",
          id: "o1"
        ),
        render(&ExerciseComponents.exercise_row/1,
          id: "row",
          exercise: %Fretmonk.Exercises.Exercise{
            id: 1,
            name: "Escalas",
            category: :theory,
            default_duration_minutes: 10,
            default_start_bpm: 60,
            default_target_bpm: 80,
            clip_count: 0,
            instructions: nil
          }
        )
      ]

      classes =
        for doc <- docs,
            value <- LazyHTML.query(doc, "[class]") |> LazyHTML.attribute("class"),
            class <- String.split(value),
            do: class

      assert classes != []
      assert Enum.filter(classes, &Regex.match?(@utility, &1)) == []
    end
  end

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

    test "marker={false} drops the dot but keeps the name (filter chips)" do
      doc =
        render(&ExerciseComponents.category_chip/1,
          category: :technique,
          id: "category-chip-technique",
          marker: false
        )

      assert count(doc, ".category-marker") == 0
      assert doc |> LazyHTML.query(".category-name") |> LazyHTML.text() != ""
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

    test "the template view uses component classes, never Tailwind utilities" do
      template = %{
        name: "Spider walk",
        category: :technique,
        default_duration_minutes: 15,
        default_start_bpm: 60,
        default_target_bpm: 120,
        instructions: "Line one\nLine two"
      }

      html =
        render_component(&ExerciseComponents.template_view/1,
          template: template,
          customize_path: "/exercises/new?template=1",
          back_path: "/exercises"
        )

      doc = doc(html)
      assert count(doc, "div.template-actions") == 1
      assert count(doc, "a#template-back.secondary-link") == 1
      assert count(doc, "p#template-instructions.template-instructions") == 1

      for utility <- ~w(flex gap-3 min-h-11 items-center px-4 whitespace-pre-line inline-flex) do
        refute html =~ ~r/class="[^"]*(?<![\w-])#{utility}(?![\w-])[^"]*"/,
               "template view still carries the utility #{utility}"
      end
    end
  end

  describe "chord label mode (042)" do
    test "material_view carries data-chord-label-mode, notes by default" do
      chords = [%{"name" => "Am"}]

      assert render(&ExerciseComponents.material_view/1, chords: chords)
             |> attrs("#template-chords", "data-chord-label-mode") == ["notes"]

      assert render(&ExerciseComponents.material_view/1,
               chords: chords,
               chord_label_mode: "intervals"
             )
             |> attrs("#template-chords", "data-chord-label-mode") == ["intervals"]
    end

    test "chord_section renders the hidden input and data-label-mode" do
      form = Phoenix.Component.to_form(%{}, as: :exercise)

      doc =
        render(&ExerciseComponents.chord_section/1, form: form, label_mode: "intervals")

      assert attrs(doc, "#chord-editor", "data-label-mode") == ["intervals"]

      assert attrs(doc, "#chord-editor #exercise_chord_label_mode", "name") == [
               "exercise[chord_label_mode]"
             ]

      assert attrs(doc, "#exercise_chord_label_mode", "value") == ["intervals"]
    end
  end

  describe "exercise_row/1" do
    @exercise %Fretmonk.Exercises.Exercise{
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

    test "an own row has a leading dot, four columns, Edit and the escaped name" do
      doc = row(@exercise)

      assert attrs(doc, "li#exercises-7", "data-origin") == ["own"]
      assert count(doc, ".exercise-row-col") == 4
      assert attrs(doc, "h3.exercise-row-name", "data-user-data") == [""]
      assert doc |> LazyHTML.query("h3.exercise-row-name") |> LazyHTML.text() =~ "<b>Spider</b>"
      assert count(doc, "h3 b") == 0
      assert attrs(doc, "a#edit-7.outline-button", "href") == ["/exercises/7"]
      assert count(doc, "#customize-7") == 0

      assert attrs(
               doc,
               "li#exercises-7 .exercise-row-title > .category-marker.exercise-row-dot",
               "aria-hidden"
             ) == [
               "true"
             ]
    end

    test "an own row is tagged Yours and says it was created by the user" do
      doc = row(@exercise)

      assert attrs(doc, ".origin-tag#exercise-tag-7", "data-origin") == ["own"]
      assert doc |> LazyHTML.query("#exercise-tag-7") |> LazyHTML.text() =~ "Seu"
      assert count(doc, "#exercise-tag-7 .origin-tag-icon") == 0

      assert doc |> LazyHTML.query("#exercise-meta-7") |> LazyHTML.text() =~
               "Técnica · criado por você"
    end

    test "an own copy of a template says it was customized from a template" do
      for copy <- [
            %{@exercise | template_id: Ecto.UUID.generate()},
            %{@exercise | source_author: "team"}
          ] do
        assert row(copy) |> LazyHTML.query("#exercise-meta-7") |> LazyHTML.text() =~
                 "personalizado a partir de um modelo"
      end
    end

    test "an own copy from a community plan names the gallery and the author, not \"created by you\"" do
      meta =
        %{@exercise | source_author: "Ana Souza"}
        |> row()
        |> LazyHTML.query("#exercise-meta-7")
        |> LazyHTML.text()

      assert meta =~ "Copiado da galeria · Ana Souza"
      refute meta =~ "criado por você"
    end

    test "a template row is tagged Template with an icon and notes an own version" do
      template = %{@exercise | team_key: "spider"}
      doc = row(template)

      assert attrs(doc, ".origin-tag#exercise-tag-7", "data-origin") == ["template"]
      assert doc |> LazyHTML.query("#exercise-tag-7") |> LazyHTML.text() =~ "Modelo"
      assert count(doc, "#exercise-tag-7 .origin-tag-icon") == 1
      meta = doc |> LazyHTML.query("#exercise-meta-7") |> LazyHTML.text()
      assert meta =~ "Técnica · Time Fretmonk"
      refute meta =~ "versão sua"

      assert row(%{template | has_own_version: true})
             |> LazyHTML.query("#exercise-meta-7")
             |> LazyHTML.text() =~ "Time Fretmonk · você tem uma versão sua"
    end

    test "the default duration goes through the single duration formatter" do
      doc = row(%{@exercise | default_duration_minutes: 90})

      assert doc |> LazyHTML.query(".exercise-row-defaults") |> LazyHTML.text() =~
               FretmonkWeb.Duration.format_block(90)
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
                 "button.clip-thumb[data-preview-key='k1'] img[alt=''][loading='lazy'][referrerpolicy='no-referrer']"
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

    test "an unnamed clip shows the video title, else Clip n by its place (#70)" do
      text = fn doc -> doc |> LazyHTML.query("#clip-name-k1") |> LazyHTML.text() end

      assert clip_doc(%{name: nil, title: "Looked up"}) |> text.() == "Looked up"

      clip = %{
        key: "k1",
        video_id: "dQw4w9WgXcQ",
        start_seconds: nil,
        end_seconds: nil,
        name: nil,
        loop: false,
        status: :pending,
        title: nil
      }

      doc = render(&ExerciseComponents.clip_row/1, %{clip: clip, index: 2})
      assert text.(doc) == "Trecho 3"
      assert ExerciseComponents.clip_display_name(clip, 0) == "Trecho 1"
    end

    test "missing bounds read like an audio item's and hide the length (#70)" do
      interval = fn doc -> doc |> LazyHTML.query(".clip-interval") |> LazyHTML.text() end

      doc = clip_doc(%{start_seconds: nil, end_seconds: nil})
      assert String.trim(interval.(doc)) == "vídeo inteiro"
      assert count(doc, ".clip-duration") == 0
      assert attrs(doc, "input[name='exercise[clips][0][end_seconds]']", "value") == []

      doc = clip_doc(%{start_seconds: 30, end_seconds: nil})
      assert String.trim(interval.(doc)) == "a partir de 0:30"

      doc = clip_doc(%{start_seconds: nil, end_seconds: 90})
      assert String.trim(interval.(doc)) == "até 1:30"
      assert count(doc, ".clip-duration") == 1
    end
  end

  describe "two_press_delete_button/1" do
    test "is an outline pill at rest; the danger look belongs to the armed state" do
      doc =
        render(&ExerciseComponents.two_press_delete_button/1,
          id: "delete-1",
          exercise: %{id: 1, name: "Escalas"}
        )

      assert attrs(doc, "button#delete-1.delete-button.outline-button", "type") == ["button"]
      assert count(doc, "button#delete-1.block-action-danger") == 0
    end
  end

  describe "summary_panel/1" do
    test "shows a mini block card and a material table with one count row per kind" do
      clips = [
        %{name: "Intro", start_seconds: 10, end_seconds: 40},
        %{name: "Solo", start_seconds: 60, end_seconds: 90}
      ]

      doc =
        render(&ExerciseComponents.summary_panel/1,
          clips: clips,
          category: :technique,
          name: "Legato",
          duration: 15,
          start_bpm: 60,
          target_bpm: 120
        )

      assert count(doc, "#exercise-summary #summary-block.plan-block-preview") == 1
      assert count(doc, "#summary-block #summary-category .category-marker") == 1
      assert doc |> LazyHTML.query("#summary-name") |> LazyHTML.text() =~ "Legato"
      assert count(doc, "table#summary-material caption") == 1
      assert doc |> LazyHTML.query("#summary-clips-count") |> LazyHTML.text() == "2"
      assert count(doc, "table#summary-material #summary-tablature") == 1
      assert count(doc, "table#summary-material #summary-fretboard") == 1
      assert count(doc, "table#summary-material[hidden]") == 0
      assert count(doc, "#summary-note") == 1
    end

    test "keeps the table with zero counts without material" do
      doc =
        render(&ExerciseComponents.summary_panel/1,
          clips: [],
          category: :theory,
          name: "",
          duration: 15,
          start_bpm: 60,
          target_bpm: 120
        )

      assert count(doc, "table#summary-material[hidden]") == 0
      assert doc |> LazyHTML.query("#summary-clips-count") |> LazyHTML.text() == "0"
      assert doc |> LazyHTML.query("#summary-audio-count") |> LazyHTML.text() == "0"
    end
  end

  describe "material_text/1" do
    @material %{clips: 0, audio: 0, tablature?: false, fretboard?: false}

    test "orders videos, audio, tablature, fretboard and pluralises in pt-BR" do
      Gettext.put_locale(FretmonkWeb.Gettext, "pt_BR")
      text = &ExerciseComponents.material_text(Map.merge(@material, &1))

      assert text.(%{clips: 2, audio: 1, tablature?: true, fretboard?: true}) ==
               "2 vídeos · 1 áudio · tablatura · braço"

      assert text.(%{audio: 3}) == "3 áudios"
      assert text.(%{audio: 1}) == "1 áudio"
      assert text.(%{tablature?: true}) == "tablatura"
      assert text.(%{}) == "Só instruções"
    end

    test "chords sit between tablature and fretboard, pluralised in both locales" do
      Gettext.put_locale(FretmonkWeb.Gettext, "pt_BR")
      text = &ExerciseComponents.material_text(Map.merge(@material, &1))

      assert text.(%{tablature?: true, chords: 3, fretboard?: true}) ==
               "tablatura · 3 acordes · braço"

      assert text.(%{chords: 1}) == "1 acorde"

      Gettext.put_locale(FretmonkWeb.Gettext, "en")
      assert text.(%{chords: 1}) == "1 chord"
      assert text.(%{chords: 12, fretboard?: true}) == "12 chords · fretboard"
    end

    test "English reads '1 audio' and '3 audio', a lone part is lowercase" do
      Gettext.put_locale(FretmonkWeb.Gettext, "en")
      text = &ExerciseComponents.material_text(Map.merge(@material, &1))

      assert text.(%{audio: 1}) == "1 audio"
      assert text.(%{audio: 3}) == "3 audio"
      assert text.(%{clips: 1, audio: 2}) == "1 video · 2 audio"
      assert text.(%{fretboard?: true}) == "fretboard"
      assert text.(%{}) == "Instructions only"
    end
  end
end
