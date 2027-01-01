defmodule FretmonkWeb.LandingComponents do
  @moduledoc """
  The pieces of the public landing page (017, `contracts/ui-landing.md`): facts, feature
  cards, steps, questions and the framed demo of the practice screen. Everything here is
  fixed sample data; the demo and the illustrations are decorative (`aria-hidden`, `inert`).
  """
  use FretmonkWeb, :html

  alias FretmonkWeb.{Format, PublicPages, TierCopy}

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
      <span class="landing-fact-value fm-numeral">{@value}</span>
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

  attr :comparison, :map, required: true
  attr :prices, :map, required: true
  attr :trial_days, :integer, required: true
  attr :page_language, :string, default: nil

  @doc """
  Free and Pro side by side, the four prices, the trial line and the legal links (spec 072,
  FR-030). Shown only with sales open. The limits, tools and prices are read from
  `Fretmonk.Entitlements`, never written here.
  """
  def tiers(assigns) do
    ~H"""
    <section
      id="landing-tiers"
      class="landing-section landing-band"
      aria-labelledby="landing-tiers-title"
    >
      <div class="landing-container landing-tiers-inner">
        <p class="landing-eyebrow">{gettext("landing.tiers.eyebrow")}</p>
        <h2 id="landing-tiers-title" class="landing-section-title">
          {gettext("landing.tiers.title")}
        </h2>
        <p class="landing-section-text">{gettext("landing.tiers.text")}</p>
        <p id="landing-trial-line" class="tag tag-active landing-trial-line">
          {ngettext("landing.tiers.trial.one", "landing.tiers.trial.other", @trial_days)}
        </p>
        <div class="landing-tier-grid">
          <section
            id="landing-tier-free"
            class="landing-tier"
            aria-labelledby="landing-tier-free-title"
          >
            <h3 id="landing-tier-free-title" class="landing-tier-title">
              {gettext("landing.tiers.free.title")}
            </h3>
            <p class="landing-tier-text">{gettext("landing.tiers.free.text")}</p>
            <ul class="landing-tier-list">
              <li :for={key <- TierCopy.limit_keys()} id={"landing-tier-free-limit-#{key}"}>
                <span>{TierCopy.limit_label(key)}</span>
                <strong>{TierCopy.limit_value(@comparison.free.limits[key])}</strong>
              </li>
            </ul>
          </section>
          <section
            id="landing-tier-pro"
            class="landing-tier landing-tier-pro"
            aria-labelledby="landing-tier-pro-title"
          >
            <h3 id="landing-tier-pro-title" class="landing-tier-title">
              {gettext("landing.tiers.pro.title")}
            </h3>
            <p class="landing-tier-text">{gettext("landing.tiers.pro.text")}</p>
            <ul class="landing-tier-list">
              <li :for={key <- TierCopy.limit_keys()} id={"landing-tier-pro-limit-#{key}"}>
                <span>{TierCopy.limit_label(key)}</span>
                <strong>{TierCopy.limit_value(@comparison.pro.limits[key])}</strong>
              </li>
            </ul>
            <p class="landing-tier-subtitle">{gettext("landing.tiers.pro.tools")}</p>
            <ul class="landing-tier-list landing-tier-tools">
              <li :for={tool <- @comparison.pro_tools} id={"landing-tier-tool-#{tool}"}>
                {TierCopy.tool_label(tool)}
              </li>
            </ul>
            <dl id="landing-prices" class="landing-prices">
              <div :for={currency <- [:usd, :brl]} class="landing-price-row">
                <dt>{currency_name(currency)}</dt>
                <dd :for={plan <- [:monthly, :yearly]}>
                  <span>{plan_name(plan)}</span>
                  <strong id={"landing-price-#{currency}-#{plan}"}>
                    {price(@prices, currency, plan)}
                  </strong>
                </dd>
              </div>
            </dl>
          </section>
        </div>
        <p class="landing-legal">
          <a id="landing-terms-link" href={PublicPages.path(:terms, @page_language)}>
            {gettext("login.terms")}
          </a>
          <a id="landing-privacy-link" href={PublicPages.path(:privacy, @page_language)}>
            {gettext("login.privacy")}
          </a>
        </p>
      </div>
    </section>
    """
  end

  defp price(prices, currency, plan) do
    case Map.get(prices, {currency, plan}) do
      cents when is_integer(cents) -> Format.money(cents, currency)
      _ -> ""
    end
  end

  defp currency_name(:usd), do: gettext("pro_page.currency.usd")
  defp currency_name(:brl), do: gettext("pro_page.currency.brl")

  defp plan_name(:monthly), do: gettext("pro_page.plan.monthly")
  defp plan_name(:yearly), do: gettext("pro_page.plan.yearly")

  @doc """
  The answer of the price question with sales open (spec 072, FR-030): the daily loop is free, the
  trial, and the four prices. It replaces 056's answer, which says paid features "may come later".
  """
  def price_answer(prices, trial_days) do
    ngettext(
      "landing.tiers.faq.a.one",
      "landing.tiers.faq.a.other",
      trial_days,
      usd_monthly: price(prices, :usd, :monthly),
      usd_yearly: price(prices, :usd, :yearly),
      brl_monthly: price(prices, :brl, :monthly),
      brl_yearly: price(prices, :brl, :yearly)
    )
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
    {:warmup, "--fm-color-category-warmup", 5, 80, false},
    {:chords, "--fm-color-category-theory", 10, 104, true},
    {:riff, "--fm-color-category-repertoire", 15, 96, false},
    {:improv, "--fm-color-category-improvisation", 10, 90, false}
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
        <span id="landing-demo-timer" class="fm-numeral landing-demo-timer">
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
          <span class="metronome-bpm fm-numeral">{gettext("landing.demo.tempo")}</span>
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
        ["--fm-color-category-warmup", "--fm-color-category-theory"],
        ["--fm-color-category-technique"],
        [
          "--fm-color-category-warmup",
          "--fm-color-category-repertoire",
          "--fm-color-category-ear"
        ],
        ["--fm-color-category-theory"],
        ["--fm-color-category-improvisation", "--fm-color-category-warmup"],
        ["--fm-color-category-repertoire"],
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

  @doc "Metronome and clean tempo card illustration: beat circles and the tempo, shown once."
  def tools_illustration(assigns) do
    ~H"""
    <div class="landing-tools-art">
      <ul class="metronome-indicator">
        <li :for={n <- 1..4} class="metronome-mark" data-current={n == 1 && ""}></li>
      </ul>
      <p class="metronome-tempo">
        <span class="metronome-bpm fm-numeral">{gettext("landing.demo.tempo")}</span>
        <span class="metronome-unit">{gettext("landing.demo.tempo_unit")}</span>
      </p>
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
