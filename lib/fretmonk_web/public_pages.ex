defmodule FretmonkWeb.PublicPages do
  @moduledoc """
  The six public, indexable addresses: landing, terms and privacy, each in English and in
  Brazilian Portuguese (specs/055-make-fretmonk-app-indexable-by/data-model.md).

  One table owns the addresses, so the canonical link, the alternates and the sitemap are
  built from the same six strings. Every absolute address is `FretmonkWeb.Endpoint.url()`
  plus a table path: never the request host, query or fragment.
  """

  use Gettext, backend: FretmonkWeb.Gettext

  @english "en-US"
  @portuguese "pt-BR"

  @paths %{
    {:landing, @english} => "/",
    {:terms, @english} => "/terms",
    {:privacy, @english} => "/privacy",
    {:landing, @portuguese} => "/pt-BR",
    {:terms, @portuguese} => "/pt-BR/terms",
    {:privacy, @portuguese} => "/pt-BR/privacy"
  }

  @pages [
    {:landing, @english},
    {:terms, @english},
    {:privacy, @english},
    {:landing, @portuguese},
    {:terms, @portuguese},
    {:privacy, @portuguese}
  ]

  @type page :: :landing | :terms | :privacy
  @type language :: String.t()

  @doc "The six `{page, language}` entries in sitemap order."
  @spec pages() :: [{page(), language()}]
  def pages, do: @pages

  @doc "Path of `page` in `language`; `nil` and `\"en-US\"` give the English path."
  @spec path(page(), language() | nil) :: String.t()
  def path(page, nil), do: path(page, @english)
  def path(page, language), do: Map.fetch!(@paths, {page, language})

  @doc "Absolute address of `page` in `language`, on the site's configured public origin."
  @spec canonical_url(page(), language() | nil) :: String.t()
  def canonical_url(page, language), do: FretmonkWeb.Endpoint.url() <> path(page, language)

  @doc "`hreflang` alternates of `page`; identical for both language versions."
  @spec alternates(page()) :: [{String.t(), String.t()}]
  def alternates(page) do
    english = canonical_url(page, @english)
    [{"en", english}, {"pt-BR", canonical_url(page, @portuguese)}, {"x-default", english}]
  end

  @doc "The six canonical addresses in `pages/0` order."
  @spec sitemap_urls() :: [String.t()]
  def sitemap_urls, do: Enum.map(@pages, fn {page, language} -> canonical_url(page, language) end)

  @doc """
  The head tags of `page` (data-model.md § 2). The canonical address and the alternates
  come from the address (`url_language`); the text and `og:locale` come from the language the
  page is rendered in (`rendered_locale`, a Gettext locale: `"pt_BR"` or anything else for
  English).
  """
  @spec head(page(), language() | nil, String.t()) :: map()
  def head(page, url_language, rendered_locale) do
    {locale, locale_alternate} =
      if rendered_locale == "pt_BR", do: {"pt_BR", "en_US"}, else: {"en_US", "pt_BR"}

    %{
      title: title(page),
      description: description(page),
      canonical: canonical_url(page, url_language),
      alternates: alternates(page),
      image: FretmonkWeb.Endpoint.url() <> "/images/og-image.png",
      image_alt: gettext("meta.preview_image.alt"),
      locale: locale,
      locale_alternate: locale_alternate,
      site_name: gettext("app.name")
    }
  end

  # The landing title already starts with the product name, so it stands alone; the other
  # pages keep the "[page] · Fretmonk" form of the root layout.
  defp title(:landing), do: gettext("page_title.landing")
  defp title(:terms), do: gettext("page_title.terms") <> " · " <> gettext("app.name")
  defp title(:privacy), do: gettext("page_title.privacy") <> " · " <> gettext("app.name")

  defp description(:landing), do: gettext("meta.description.landing")
  defp description(:terms), do: gettext("meta.description.terms")
  defp description(:privacy), do: gettext("meta.description.privacy")
end
