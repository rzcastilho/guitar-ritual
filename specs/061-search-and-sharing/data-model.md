# Data Model: Plans found in search and shared with a preview

**Feature**: 061-search-and-sharing | **Date**: 2026-12-28

**No migration.** Every entity below is derived, on each request, from tables that already exist:
`gallery_plans` (`Fretmonk.Gallery.ReadyPlan`), `gallery_plan_texts`
(`Fretmonk.Gallery.ReadyPlanText`) and `publications` (`Fretmonk.Publications.Publication`). Nothing
about a reader, a share or a fetch is stored (FR-026, constitution IV). The per-client opening
counter of spec 059 (`FretmonkWeb.PublicPlanLimiter`) is unchanged.

## 1. Findable plan (derived)

A row that a visitor may read, so that search engines and chat services may read it too.

| Kind | Source | Findable when | Identity |
|---|---|---|---|
| Team plan | `gallery_plans` | `listed = true` | `team_key` (matches `Gallery @key_format`) |
| Community plan | `publications` | `status = :published` **and** `reach = :public` | `id` (UUID) |

Never findable: `listed = false`; `status` in `[:withdrawn_by_author, :withdrawn_by_team]`;
`reach = :signed_in`; an erased publication; an unknown key or id. This is exactly
`Gallery.access(nil, target) == :readable` for the plan targets, so the sitemap and the page gate
cannot disagree (a test asserts the equivalence over a seeded set).

Fields used by this feature (all already exist):

| Field | Team plan | Community plan | Used for |
|---|---|---|---|
| title | `gallery_plans.title` (pt) / `gallery_plan_texts.title` (en) via `Gallery.localize/2` | `publications.title` | title, Share `title` |
| description | same path; `""` when the language's text is blank | `publications.description` | short description |
| level | `level` | `level` | facts line, fallback sentence |
| study_days | `study_days` | `study_days` | facts line, fallback sentence |
| weekly_minutes | `weekly_minutes` | `weekly_minutes` | facts line, fallback sentence |
| languages | **new derived field** on the map of `Gallery.get_plan/3`: sorted content languages with a `gallery_plan_texts` row (`["en","pt"]` or `["pt"]`) | none (never declared, FR-009) | preferred address, alternates, sitemap |

Invariant (from `Fretmonk.Gallery.PlanInput` and `plan_attrs/1`): a listed team plan always has a
Portuguese text. So `languages` is `["pt"]` or `["en","pt"]`; English-only never occurs.

## 2. Page head (derived, `FretmonkWeb.PlanPages`)

The map passed to `Layouts.seo_head/1` as `@seo` (shape of spec 055's
`FretmonkWeb.PublicPages.head/3`, with two optional relaxations).

| Key | Plan page | Gallery list | Spec 055 pages |
|---|---|---|---|
| `title` | plan title as written + " · " + `app.name`; `app.name` alone when blank | `page_title.gallery` + " · " + `app.name` | unchanged |
| `description` | short description (§ 3) | `meta.description.gallery` | unchanged |
| `preview_description` | facts line (§ 4) | = `description` | absent → `description` |
| `canonical` | preferred URL (§ 5) | `Endpoint.url() <> "/gallery"` | unchanged |
| `alternates` | § 5 table; `[]` for pt-only and community | `[]` | unchanged |
| `image`, `image_alt`, `site_name` | spec 055 values | spec 055 values | unchanged |
| `locale`, `locale_alternate` | § 5 table; `nil` for community | `nil` | unchanged |

Validation: every string is plain text; HEEx escapes it in attributes and in `<title>` (FR-006).
Whitespace runs (line breaks included) collapse to one space before use.

Lifecycle: built in `GalleryPlanLive.read/3` only for `{:plan, plan}`; `nil` in every other state
(exercise, not found, sign-in required, rate limited). Built once in `GalleryLive.mount/3` for the
list.

## 3. Short description

```
short_description(text, fallback):
  t = collapse_whitespace(text) |> trim
  t == ""            -> fallback
  graphemes(t) <= 160 -> t
  otherwise          -> cut = first 159 graphemes, cut back to last " " if one exists,
                        trim right, append "…"   (result <= 160 graphemes)
fallback = gettext("meta.description.plan_fallback", level: Level.label(level),
                   load: GalleryComponents.load(study_days, weekly_minutes))
```

Language: the content language of the head (§ 5): the page's language for bilingual team plans and
the product words of community plans; Portuguese for pt-only team plans.

## 4. Facts line (preview)

`Level.label(level) <> " · " <> GalleryComponents.load(study_days, weekly_minutes)`, in the head's
language. Example (en): "Intermediate · 5 days · 2h 30 a week". Contains no author, topic,
description or exercise text.

## 5. Preferred address and language versions

`origin = FretmonkWeb.Endpoint.url()`; `en_path = "/gallery/plans/" <> key`;
`pt_path = "/pt-BR" <> en_path`; `pub_path = "/gallery/publications/" <> id`.

| Case | Head language | `canonical` / `og:url` / Share URL | `alternates` (`hreflang` → URL) | `locale` / `locale_alternate` |
|---|---|---|---|---|
| Team, `["en","pt"]`, shown in English (existing address) | en | `origin <> en_path` | `en` → en, `pt-BR` → pt, `x-default` → en | `en_US` / `pt_BR` |
| Team, `["en","pt"]`, shown in Portuguese (existing address, Portuguese browser or account) | pt | `origin <> pt_path` | same | `pt_BR` / `en_US` |
| Team, `["en","pt"]`, `/pt-BR` address | pt | `origin <> pt_path` | same | `pt_BR` / `en_US` |
| Team, `["pt"]`, either address | pt | `origin <> pt_path` | `[]` | `pt_BR` / `nil` |
| Community | page language (product words only) | `origin <> pub_path` | `[]` | `nil` / `nil` |
| Gallery list, any params | page language | `origin <> "/gallery"` | `[]` | `nil` / `nil` |

"Shown in Portuguese" on the existing address = the LiveView's `locale` assign is `"pt-BR"` (browser
for visitors, account language for signed-in users, spec 059). A pseudo-locale (test-only i18n
layout check) is treated as English.

## 6. Site map entry (derived)

Ordered list of absolute URLs, each a bare `<url><loc>` with XML-escaped text:

1. `PublicPages.sitemap_urls/0` (six, unchanged order).
2. `origin <> "/gallery"`.
3. For each findable team plan ordered by `team_key`: `origin <> en_path` (only when `languages`
   contains `"en"`), then `origin <> pt_path`.
4. For each findable community plan ordered by `id`: `origin <> pub_path`.

Uniqueness: keys and ids are unique, and a key's two paths differ, so no URL repeats. Freshness: the
list is computed on every request from the database (no cache), so it follows every change on the
next request (FR-012).

## 7. Share payload (client only)

| Field | Value | Source |
|---|---|---|
| `title` | plan title as written (no product name) | `data-title` |
| `url` | preferred URL (§ 5) | `data-url` |
| `text` | not sent | — |

Not persisted; never sent to the server.

## 8. State: language of a request to a plan address

```
/pt-BR/gallery/plans/:key[...]     -> forced pt-BR (on_mount {:page_language, "pt-BR"}); session and account untouched
/gallery/plans/:key[...]           -> unchanged (visitor: session/accept-language; signed in: account)
/gallery/publications/:id[...]     -> unchanged
/pt-BR/gallery/publications/...    -> no route (404)
```
