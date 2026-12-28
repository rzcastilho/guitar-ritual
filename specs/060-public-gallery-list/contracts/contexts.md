# Contract: context and web module functions (060)

`reader :: Fretmonk.Accounts.Scope.t() | nil` (`nil` = visitor), as in spec 059.
Every function here is read-only; no write path accepts `nil`.

## `Fretmonk.Gallery`

```elixir
@spec list_plans(reader(), filters(), non_neg_integer(), String.t()) :: [card()]
@spec count_plans(reader(), filters(), String.t()) :: non_neg_integer()
@spec any_plans?(reader()) :: boolean()
@spec landing_plans(String.t(), pos_integer()) :: [card()]
```

- `list_plans/4`, `count_plans/3`: the 4th/3rd argument is the content language
  (`Languages.content/1` code). For `%Scope{}` it is ignored in favour of the account's language,
  so a signed-in result is identical to today; the existing `list_plans/3` and `count_plans/2`
  remain as `%Scope{}`-only wrappers.
- For `nil`: the community side adds `reach == :public`; `own?` is `false`; team cards unchanged.
- Search (`q`) applies to the same set as the cards and the count: a word that only appears in a
  `:signed_in` publication yields `[]` / `0` for `nil` (FR-002, US2-7).
- `any_plans?(nil)`: `true` iff a listed team plan or a `:published` `:public` publication exists.
- `landing_plans(language, limit \\ 3)`: listed team plans, `published_at DESC, title_key, id`,
  `limit`, localized; returns cards with `kind: :team`, `author_name: nil`, `own?: false`.
- Order, page size (20), 200-character search cut, tsquery sanitizing: unchanged.

## `FretmonkWeb.PublicPlanLimiter`

```elixir
@type bucket :: :plan_page | :gallery_list
@spec hit(bucket(), address()) :: :ok | {:limited, pos_integer()}
@spec hit(address()) :: :ok | {:limited, pos_integer()}   # = hit(:plan_page, address)
@spec exhaust(bucket(), address()) :: :ok                  # test-only
```

Same config row (`limit: 60, window_s: 60`), applied per `{bucket, address}`. `reset/0` and the sweep
cover both buckets.

## `FretmonkWeb.Plugs.GalleryListGate` (new)

`call(conn, _)`: `PublicPlanLimiter.hit(:gallery_list, ClientAddress.from_conn(conn))`; `:ok` → conn
unchanged (no robots header, no status change); `{:limited, s}` → the shared rate-limited response
(429, `retry-after`, `no-store, private`, `noindex`, `PublicPlanHTML :rate_limited`) and `halt`.
The rate-limited rendering is moved to one function (e.g. `FretmonkWeb.PublicPlanHTML.rate_limited/2`
or a private helper module) used by both `PublicPlanGate` and `GalleryListGate`.

## `FretmonkWeb.Layouts.visitor/1`

Attrs `sign_in_href`, `current_destination`, plus `start_free_primary` (boolean, default `false`).
Actions slot renders `#visitor-sign-in` (`outline-button`, `visitor.sign_in`) and
`#visitor-start-free` (`landing.start_free`; `primary-button` when `start_free_primary`, else
`outline-button`), both `href={@sign_in_href}`. `GalleryLive` passes `start_free_primary`; the
spec 059 plan pages keep the default, so their one accent fill is unchanged (research R-06).

## `FretmonkWeb.GalleryLive`

- `mount/3`: works with `current_scope` `nil` or `%Scope{}`; assigns `content_language` from
  `socket.assigns[:locale]` for visitors.
- `handle_params/3`: calls the reader-aware functions with `current_scope`; assigns `sign_in_href`
  (visitor only) from the normalized filters.
- `handle_event("filter", …)`: `replace: true` only when level/topic/source are unchanged (research R-08).
- `render/1`: `Layouts.visitor` when `current_scope` is `nil`, else `Layouts.frame` (as today).
- Emits no feature-use event, writes nothing.

## `FretmonkWeb.PageController.landing/2`

Assigns `:landing_plans` = `Gallery.landing_plans(content_language_of_rendered_page)`, rescuing any
error to `[]` (logged by exception module only) so the landing page always renders.
