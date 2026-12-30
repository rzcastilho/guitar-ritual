defmodule FretmonkWeb.PageHTML do
  @moduledoc """
  Templates of the public screens: landing, sign-in, terms and privacy.
  """
  use FretmonkWeb, :html

  import FretmonkWeb.StateComponents, only: [notice: 1]
  import FretmonkWeb.LandingComponents

  alias FretmonkWeb.GalleryComponents

  embed_templates "page_html/*"

  # The stylesheet of the self-contained /offline page: tokens, fonts and the
  # token-only offline rules, compiled in (data-model.md § 5).
  @offline_css_files ~w(tokens.css fonts.css offline.css)
                     |> Enum.map(&Path.expand("../../../assets/css/#{&1}", __DIR__))

  for file <- @offline_css_files, do: @external_resource(file)

  @offline_css @offline_css_files |> Enum.map_join("\n", &File.read!/1)

  @doc "The inline stylesheet of the offline page."
  def offline_css, do: @offline_css

  # The font files the stylesheets name: kept with the offline shell so it looks the same without
  # a connection (065, R-03). Read from `fonts.css`, so a new face is listed without a second edit.
  @offline_font_paths ~r{url\("(/fonts/[^"]+\.woff2)"\)}
                      |> Regex.scan(File.read!(Enum.at(@offline_css_files, 1)),
                        capture: :all_but_first
                      )
                      |> List.flatten()
                      |> Enum.uniq()

  @doc """
  The runtime static files of the offline shell besides `app.css` and `app.js`, which the page
  links: what the worker caches with `/offline` (contracts/service-worker-offline.md § Cache).
  """
  def precache_files, do: Enum.map(@offline_font_paths, &FretmonkWeb.Endpoint.static_path/1)

  # The Playwright timing specs read the click and paint times the engine records when this
  # attribute is present; it exists only in builds with the test-only routes (as on /practice).
  if Application.compile_env(:fretmonk, :test_routes, false) do
    defp metronome_probe, do: ""
  else
    defp metronome_probe, do: nil
  end

  @doc "The text of the account-deleted notice in the language the account was deleted in."
  def account_deleted_text(code, part) do
    Gettext.with_locale(FretmonkWeb.Gettext, Fretmonk.Languages.gettext_locale(code), fn ->
      case part do
        :title -> gettext("login.account_deleted.title")
        :text -> gettext("login.account_deleted.text")
      end
    end)
  end

  @doc """
  The nine measured features by name, in the page language, joined as one list ("a, b and c").
  Each name is its own Gettext string (feature 058, research R-11).
  """
  def feature_use_names do
    [
      gettext("privacy.feature_use.name.speed_trainer"),
      gettext("privacy.feature_use.name.note_reader"),
      gettext("privacy.feature_use.name.recorder"),
      gettext("privacy.feature_use.name.backing_audio"),
      gettext("privacy.feature_use.name.speed_control"),
      gettext("privacy.feature_use.name.tab_variation_switching"),
      gettext("privacy.feature_use.name.fretboard_editing"),
      gettext("privacy.feature_use.name.multiple_active_plans"),
      gettext("privacy.feature_use.name.older_history")
    ]
    |> join_names()
  end

  defp join_names(names) do
    {rest, [last]} = Enum.split(names, -1)
    gettext("privacy.feature_use.join_last", rest: Enum.join(rest, ", "), last: last)
  end

  @separator "\u001F"

  @doc """
  The agreement line of the sign-in card: one translated sentence with the terms and
  privacy links in the positions the catalog gives them (research R-07). The sentence
  is translated with sentinel bindings and split on them, so no translated text is
  rendered as raw HTML.
  """
  def agreement(assigns) do
    parts =
      gettext("login.agreement",
        terms: "#{@separator}terms#{@separator}",
        privacy: "#{@separator}privacy#{@separator}"
      )
      |> String.split(@separator)

    assigns = assign(assigns, :parts, parts)

    ~H"""
    <p id="sign-in-agreement"><.agreement_part :for={part <- @parts} part={part} /></p>
    """
  end

  attr :part, :string, required: true

  defp agreement_part(%{part: "terms"} = assigns) do
    ~H"""
    <.link id="terms-link" href={~p"/terms"} class="inline-link">{gettext("login.terms")}</.link>
    """
  end

  defp agreement_part(%{part: "privacy"} = assigns) do
    ~H"""
    <.link id="privacy-link" href={~p"/privacy"} class="inline-link">{gettext("login.privacy")}</.link>
    """
  end

  defp agreement_part(assigns) do
    ~H"""
    {@part}
    """
  end
end
