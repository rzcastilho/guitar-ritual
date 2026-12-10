defmodule GuitarRitualWeb.LandingComponents do
  @moduledoc """
  The pieces of the public landing page (017, `contracts/ui-landing.md`): facts, feature
  cards, steps, questions and the framed demo of the practice screen. Everything here is
  fixed sample data; the demo and the illustrations are decorative (`aria-hidden`, `inert`).
  """
  use GuitarRitualWeb, :html

  @separator "\u001F"

  @doc """
  The hero headline: one translated sentence with the highlighted word in the position the
  catalog gives it. Translated with a sentinel binding and split on it, so no translated
  text is rendered as raw HTML.
  """
  def hero_title(assigns) do
    parts =
      "landing.hero.title"
      |> gettext(ritual: "#{@separator}ritual#{@separator}")
      |> String.split(@separator)

    assigns = assign(assigns, :parts, parts)

    ~H"""
    <.title_part :for={part <- @parts} part={part} />
    """
  end

  # One component per part, rendered from a one-line `:for`, so no whitespace text node is
  # inserted before the comma that follows the highlighted word (R-15).
  attr :part, :string, required: true

  defp title_part(%{part: "ritual"} = assigns) do
    ~H"""
    <span class="landing-gradient-word">{gettext("landing.hero.title_highlight")}</span>
    """
  end

  defp title_part(assigns) do
    ~H"""
    {@part}
    """
  end

  attr :value, :string, required: true
  attr :label, :string, required: true

  def fact(assigns) do
    ~H"""
    <li class="landing-fact">
      <span class="landing-fact-value gr-numeral">{@value}</span>
      <span class="landing-fact-label">{@label}</span>
    </li>
    """
  end

  attr :id, :string, required: true
  attr :wide, :boolean, default: false
  attr :title, :string, required: true
  attr :text, :string, required: true
  slot :illustration, required: true

  def feature_card(assigns) do
    ~H"""
    <li id={@id} class={["landing-card", @wide && "landing-card-wide"]}>
      <div class="landing-card-illustration" aria-hidden="true" inert>
        {render_slot(@illustration)}
      </div>
      <h3 class="landing-card-title">{@title}</h3>
      <p class="landing-card-text">{@text}</p>
    </li>
    """
  end

  attr :title, :string, required: true
  attr :text, :string, required: true

  def step(assigns) do
    ~H"""
    <li class="landing-step">
      <h3 class="landing-step-title">{@title}</h3>
      <p class="landing-step-text">{@text}</p>
    </li>
    """
  end

  attr :id, :string, required: true
  attr :question, :string, required: true
  attr :answer, :string, required: true

  def question(assigns) do
    ~H"""
    <details id={@id} class="landing-question">
      <summary>
        {@question}
        <.icon name="hero-chevron-down" class="landing-question-icon" />
      </summary>
      <p>{@answer}</p>
    </details>
    """
  end

  @blocks [
    {:warmup, "--gr-color-category-warmup", 5, 80, false},
    {:chords, "--gr-color-category-theory", 10, 104, true},
    {:riff, "--gr-color-category-repertoire", 15, 96, false},
    {:improv, "--gr-color-category-improvisation", 10, 90, false}
  ]

  defp block_name(:warmup), do: gettext("landing.demo.block.warmup")
  defp block_name(:chords), do: gettext("landing.demo.block.chords")
  defp block_name(:riff), do: gettext("landing.demo.block.riff")
  defp block_name(:improv), do: gettext("landing.demo.block.improv")

  @doc """
  The framed demo of the practice screen: block list, timer and metronome. The frame is
  inert and hidden from assistive technology; the figure around it is one labeled image.
  `landing.ts` moves the timer and the glowing beat.
  """
  def demo_frame(assigns) do
    assigns = assign(assigns, :blocks, @blocks)

    ~H"""
    <div class="landing-demo-frame" inert aria-hidden="true">
      <div class="landing-demo-blocks-column">
        <p class="landing-demo-day">{gettext("landing.demo.day")}</p>
        <ol class="landing-demo-blocks">
          <li
            :for={{{key, color, minutes, bpm, current?}, index} <- Enum.with_index(@blocks, 1)}
            class="practice-block-item landing-demo-block"
          >
            <div class="practice-block" aria-pressed={to_string(current?)}>
              <span class="practice-block-number">{gettext("landing.demo.beat", n: index)}</span>
              <span class="practice-block-name">{block_name(key)}</span>
              <span class="practice-block-meta">
                <span class="category-marker" style={"background: var(#{color})"}></span>
                {gettext("landing.demo.block_meta", minutes: minutes, bpm: bpm)}
              </span>
            </div>
          </li>
        </ol>
      </div>
      <div class="card practice-timer-card landing-demo-timer-card">
        <p class="landing-demo-timer-label">{gettext("landing.demo.timer_label")}</p>
        <span id="landing-demo-timer" class="gr-numeral landing-demo-timer">
          {gettext("landing.demo.timer_start")}
        </span>
      </div>
      <div class="metronome landing-demo-metronome">
        <ul class="metronome-indicator">
          <li
            :for={n <- 1..4}
            id={"landing-demo-beat-#{n}"}
            class="metronome-mark"
            data-current={n == 1 && ""}
          >
          </li>
        </ul>
        <p class="metronome-tempo">
          <span class="metronome-bpm gr-numeral">{gettext("landing.demo.tempo")}</span>
          <span class="metronome-unit">{gettext("landing.demo.tempo_unit")}</span>
        </p>
      </div>
    </div>
    """
  end

  @doc "Weekly plan card illustration: seven day columns of category-colored blocks."
  def plan_illustration(assigns) do
    assigns =
      assign(assigns, :days, [
        ["--gr-color-category-warmup", "--gr-color-category-theory"],
        ["--gr-color-category-technique"],
        [
          "--gr-color-category-warmup",
          "--gr-color-category-repertoire",
          "--gr-color-category-ear"
        ],
        ["--gr-color-category-theory"],
        ["--gr-color-category-improvisation", "--gr-color-category-warmup"],
        ["--gr-color-category-repertoire"],
        []
      ])

    ~H"""
    <div class="landing-plan-art">
      <div :for={blocks <- @days} class="landing-plan-day">
        <span :for={color <- blocks} class="landing-plan-block" style={"background: var(#{color})"}></span>
      </div>
    </div>
    """
  end

  @doc "Metronome and clean tempo card illustration: beat circles, tempo and an entry token."
  def tools_illustration(assigns) do
    ~H"""
    <div class="landing-tools-art">
      <ul class="metronome-indicator">
        <li :for={n <- 1..4} class="metronome-mark" data-current={n == 1 && ""}></li>
      </ul>
      <p class="metronome-tempo">
        <span class="metronome-bpm gr-numeral">{gettext("landing.demo.tempo")}</span>
        <span class="metronome-unit">{gettext("landing.demo.tempo_unit")}</span>
      </p>
      <span class="landing-tempo-token gr-numeral">
        <span>{gettext("landing.demo.tempo")}</span>
        <span>{gettext("landing.demo.tempo_unit")}</span>
      </span>
    </div>
    """
  end

  @doc "Video clips card illustration: position bar with start and end marks and a looped span."
  def video_illustration(assigns) do
    ~H"""
    <div class="landing-video-art">
      <div class="landing-video-bar">
        <span class="landing-video-loop"></span>
        <span class="landing-video-mark landing-video-mark-start"></span>
        <span class="landing-video-mark landing-video-mark-end"></span>
      </div>
    </div>
    """
  end
end
