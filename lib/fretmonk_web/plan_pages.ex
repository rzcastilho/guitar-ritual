defmodule FretmonkWeb.PlanPages do
  @moduledoc """
  The addresses and head texts of the public plan pages (spec 061, data-model.md).

  Pure functions over values the caller already has: nothing here reads the request host,
  query or fragment, so every absolute address is `FretmonkWeb.Endpoint.url()` plus a path
  built from a plan key or a publication id (FR-005). Texts come from Gettext in the *head
  language* (`"en-US"` or `"pt-BR"`), which can differ from the language of the page chrome
  for a Portuguese-only team plan.
  """

  use Gettext, backend: FretmonkWeb.Gettext

  alias Fretmonk.Gallery.Level
  alias Fretmonk.Languages
  alias FretmonkWeb.GalleryComponents
  alias FretmonkWeb.PublicPages

  @english "en-US"
  @portuguese "pt-BR"

  @max_description 160

  @type language :: String.t()
  @type target :: {:team, String.t(), [String.t()]} | {:community, String.t()}

  @doc "The site's public origin, from the endpoint configuration."
  @spec origin() :: String.t()
  def origin, do: FretmonkWeb.Endpoint.url()

  @doc """
  The paths of one plan (data-model.md `Preferred address`): `en_path` and `pt_path` for a team
  plan key, `pub_path` for a community publication id.
  """
  @spec paths({:team, String.t()} | {:community, String.t()}) :: map()
  def paths({:team, key}) do
    en_path = "/gallery/plans/" <> key
    %{en_path: en_path, pt_path: "/pt-BR" <> en_path}
  end

  def paths({:community, id}), do: %{pub_path: "/gallery/publications/" <> id}

  @doc """
  The language of the head of a team plan: Portuguese when the plan has no English text or the
  page is shown in Portuguese, English otherwise (a pseudo-locale counts as English).
  `locale` is the `locale` assign of the page.
  """
  @spec head_language([String.t()], String.t() | nil) :: language()
  def head_language(languages, locale) do
    cond do
      "en" not in languages -> @portuguese
      locale == @portuguese -> @portuguese
      true -> @english
    end
  end

  @doc """
  The preferred address of a plan: the address of the language shown. `locale` is the page's
  `locale` assign; a community plan has one address whatever the language.
  """
  @spec preferred_url(target(), String.t() | nil) :: String.t()
  def preferred_url({:team, key, languages}, locale) do
    %{en_path: en_path, pt_path: pt_path} = paths({:team, key})

    case head_language(languages, locale) do
      @portuguese -> origin() <> pt_path
      @english -> origin() <> en_path
    end
  end

  def preferred_url({:community, id}, _locale), do: origin() <> paths({:community, id}).pub_path

  @doc """
  The address "Share" puts in the menu or the clipboard (data-model.md `Share payload`): the
  preferred address of a readable plan, never the request's query, filters or `return_to`.
  `plan` is the map of `Gallery.get_plan/3` or `Gallery.get_publication/2`.
  """
  @spec share_url(map(), String.t() | nil) :: String.t()
  def share_url(%{kind: :community, id: id}, locale),
    do: preferred_url({:community, id}, locale)

  def share_url(%{key: key, languages: languages}, locale),
    do: preferred_url({:team, key, languages}, locale)

  @doc """
  The title of a plan as written, with whitespace runs (line breaks included) collapsed; `""`
  when blank (the page then carries the product name alone).
  """
  @spec plan_title(map()) :: String.t()
  def plan_title(%{title: title}), do: (title || "") |> String.split() |> Enum.join(" ")

  @doc """
  The `@seo` map of a readable plan page (data-model.md `Page head`), for `Layouts.seo_head/1`.
  `plan` is the map of `Gallery.get_plan/3` or `Gallery.get_publication/2`; `locale` is the
  page's `locale` assign. `preview_description` is the facts line (level and load, in the head
  language) so a chat preview carries no author, topic, description or exercise text (FR-013).
  """
  @spec head(map(), String.t() | nil) :: map()
  def head(%{kind: :community} = plan, locale) do
    language = page_language(locale)

    %{
      title: head_title(plan, language),
      description: describe(plan, language),
      preview_description: preview(plan, language),
      canonical: preferred_url({:community, plan.id}, locale),
      alternates: [],
      image: origin() <> "/images/og-image.png",
      image_alt: in_language(language, fn -> gettext("meta.preview_image.alt") end),
      locale: nil,
      locale_alternate: nil,
      site_name: gettext("app.name")
    }
  end

  def head(%{key: key, languages: languages} = plan, locale) do
    language = head_language(languages, locale)
    bilingual? = "en" in languages
    target = {:team, key, languages}
    %{en_path: en_path, pt_path: pt_path} = paths({:team, key})

    {og_locale, og_alternate} =
      if language == @portuguese, do: {"pt_BR", "en_US"}, else: {"en_US", "pt_BR"}

    %{
      title: head_title(plan, language),
      description: describe(plan, language),
      preview_description: preview(plan, language),
      canonical: preferred_url(target, locale),
      alternates:
        if(bilingual?,
          do: [
            {"en", origin() <> en_path},
            {"pt-BR", origin() <> pt_path},
            {"x-default", origin() <> en_path}
          ],
          else: []
        ),
      image: origin() <> "/images/og-image.png",
      image_alt: in_language(language, fn -> gettext("meta.preview_image.alt") end),
      locale: og_locale,
      locale_alternate: if(bilingual?, do: og_alternate),
      site_name: gettext("app.name")
    }
  end

  # The product words of a community plan follow the page; a pseudo-locale keeps the process's.
  defp page_language(locale) when locale in [@english, @portuguese], do: locale
  defp page_language(_locale), do: nil

  @doc """
  The `@seo` map of the gallery list (contracts/head-tags.md § 3): one title, description and
  preferred address for every variant of `/gallery`, whatever its filters or `limit`, so the
  variants do not compete (R-09). No alternates and no locale: the list has one address.
  """
  @spec list_head() :: map()
  def list_head do
    description = gettext("meta.description.gallery")

    %{
      title: gettext("page_title.gallery") <> " · " <> gettext("app.name"),
      description: description,
      preview_description: description,
      canonical: origin() <> "/gallery",
      alternates: [],
      image: origin() <> "/images/og-image.png",
      image_alt: gettext("meta.preview_image.alt"),
      locale: nil,
      locale_alternate: nil,
      site_name: gettext("app.name")
    }
  end

  defp head_title(plan, language) do
    app_name = in_language(language, fn -> gettext("app.name") end)

    case plan_title(plan) do
      "" -> app_name
      title -> title <> " · " <> app_name
    end
  end

  defp preview(plan, language),
    do: facts_line(plan.level, plan.study_days, plan.weekly_minutes, language)

  defp describe(plan, language) do
    fallback = fallback(plan.level, plan.study_days, plan.weekly_minutes, language)
    short_description(plan[:description], fallback)
  end

  @doc """
  A short description for a search result: whitespace collapsed, at most 160 graphemes, cut
  at a word with an ellipsis; `fallback` when nothing is left (data-model.md `Short
  description`).
  """
  @spec short_description(String.t() | nil, String.t()) :: String.t()
  def short_description(text, fallback) do
    collapsed = (text || "") |> String.split() |> Enum.join(" ")
    graphemes = String.graphemes(collapsed)

    cond do
      collapsed == "" -> fallback
      length(graphemes) <= @max_description -> collapsed
      true -> truncate(graphemes)
    end
  end

  defp truncate(graphemes) do
    head = graphemes |> Enum.take(@max_description - 1) |> Enum.join()

    cut =
      case :binary.matches(head, " ") do
        [] ->
          head

        matches ->
          {position, _length} = List.last(matches)
          binary_part(head, 0, position)
      end

    String.trim_trailing(cut) <> "…"
  end

  @doc """
  The sentence used when a plan has no description: level and load, in `language`
  (`nil` = the current locale).
  """
  @spec fallback(String.t(), pos_integer(), non_neg_integer(), language() | nil) :: String.t()
  def fallback(level, study_days, weekly_minutes, language \\ nil) do
    in_language(language, fn ->
      gettext("meta.description.plan_fallback",
        level: Level.label(level),
        load: GalleryComponents.load(study_days, weekly_minutes)
      )
    end)
  end

  @doc """
  The preview line of a plan: "[level] · [load]" in `language` (`nil` = the current locale).
  It carries no author, topic, description or exercise text.
  """
  @spec facts_line(String.t(), pos_integer(), non_neg_integer(), language() | nil) :: String.t()
  def facts_line(level, study_days, weekly_minutes, language \\ nil) do
    in_language(language, fn ->
      Level.label(level) <> " · " <> GalleryComponents.load(study_days, weekly_minutes)
    end)
  end

  @doc """
  The site map addresses in order (data-model.md `Site map entry`): the six public pages, the
  gallery list, each team plan (English address only when it has English text, then the
  Portuguese one) and each community publication. `findable` is `Fretmonk.Gallery.findable_plans/0`.
  """
  @spec sitemap_urls(%{team: [map()], community: [String.t()]}) :: [String.t()]
  def sitemap_urls(%{team: team, community: community}) do
    team_urls =
      Enum.flat_map(team, fn %{key: key, languages: languages} ->
        %{en_path: en_path, pt_path: pt_path} = paths({:team, key})
        english = if "en" in languages, do: [origin() <> en_path], else: []
        english ++ [origin() <> pt_path]
      end)

    community_urls = Enum.map(community, &(origin() <> paths({:community, &1}).pub_path))

    PublicPages.sitemap_urls() ++ [origin() <> "/gallery"] ++ team_urls ++ community_urls
  end

  defp in_language(nil, fun), do: fun.()

  defp in_language(code, fun),
    do: Gettext.with_locale(FretmonkWeb.Gettext, Languages.gettext_locale(code), fun)
end
