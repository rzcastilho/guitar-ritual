# Contract: context functions (059)

## `Fretmonk.Gallery` (read side)

```elixir
@type reader :: Scope.t() | nil
@type target ::
        {:team_plan, key :: term()}
        | {:team_exercise, key :: term(), template_key :: term()}
        | {:publication, id :: term()}
        | {:publication_exercise, id :: term(), ref :: term()}

@spec access(reader(), target()) :: :readable | :sign_in_required | :unavailable

@spec get_plan(reader(), term(), language :: String.t()) :: {:ok, map()} | {:error, :not_found}
@spec get_plan_exercise(reader(), term(), term(), String.t()) :: {:ok, map()} | {:error, :not_found}
@spec get_publication(reader(), term()) ::
        {:ok, map()} | {:error, :not_found} | {:error, :sign_in_required}
@spec get_publication_exercise(reader(), term(), term()) ::
        {:ok, map()} | {:error, :not_found} | {:error, :sign_in_required}
```

- `nil` reader: `own?: false`; publications with `reach: :signed_in` give
  `{:error, :sign_in_required}` and nothing else (FR-017).
- The existing 2-/3-arity signatures with a `%Scope{}` keep working (language from the user's
  locale); the visitor call passes the request language explicitly.
- `{:error, :not_found}` for every not-readable cause, never distinguished (FR-018).
- `list_plans/3`, `count_plans/2`, `fetch_for_copy/2`, `fetch_publication_for_copy/1` are
  unchanged (copy remains a signed-in action; copying a `signed_in`-reach publication by a
  signed-in user stays allowed as today).

## `Fretmonk.Publications` (write side, owner only)

```elixir
@spec make_public(Scope.t(), request_id :: term(), plan_id :: term()) ::
        {:ok, %{publication_id: binary(), already_public?: boolean(), duplicate: boolean()}}
        | :not_found | :gone | :failed

@spec publish_state(Scope.t(), term()) :: map()   # gains :reach (:signed_in | :public | nil)
```

- `make_public/3`: through `Ledger.run(user.id, request_id, "make_publication_public", ...)`;
  locks the owner's `:published` publication of `plan_id`; `:signed_in` → `:public` with
  `made_public_at = Clock.utc_now()`; already public → `already_public?: true`, no write;
  not owner / no publication / withdrawn / team-withdrawn → `:not_found`.
- `publish/4` (insert and republish) sets reach public; `update_publication/4` sets reach
  public when it was `:signed_in` — in the same transaction as the snapshot replacement, so a
  failed update changes neither (FR-015a).
- `preview_update/3` result gains `makes_public?: boolean` (true when current reach is
  `:signed_in`), consumed by the update screen.

## `Fretmonk.Moderation`

No signature change. `apply_transition/4` for `:withdraw` and `:restore` MUST NOT change
`reach` or `made_public_at` (asserted by test, FR-013, FR-020).

## `Fretmonk.DataExport`

Export document gains top-level `"publications"`: list of
`%{"id", "title", "status", "reach", "made_public_at", "published_at"}` for the user's
publications, any status.

## `FretmonkWeb.PublicPlanLimiter`

```elixir
@spec hit(:inet.ip_address()) :: :ok | {:limited, retry_after_s :: pos_integer()}
@spec reset() :: :ok   # test only
```

Limit and window from `Application.get_env(:fretmonk, FretmonkWeb.PublicPlanLimiter)`
(`limit: 60, window_s: 60`). Started in `Fretmonk.Application` before `FretmonkWeb.Endpoint`.

## `FretmonkWeb.UserAuth`

```elixir
def on_mount(:mount_current_scope, params, session, socket)   # scope or nil; visitor locale
def visitor_session(conn) :: %{optional(String.t()) => String.t()}  # "visitor_locale", "client_address"
```

`mount_current_scope` with a valid token behaves like `:require_authenticated` (assign scope,
locale, `current_path` hook, per-event revalidation) except that a revoked token assigns
`nil` instead of redirecting; without a token it assigns `current_scope: nil`, sets the Gettext
locale from `"visitor_locale"` and attaches the `current_path` hook.

`FrameHooks.on_mount(:default, ...)` keeps working with a `nil` scope: the account-menu events
(`theme:set`, `language:set`, `session_end_animation:set`, `welcome:seen`) are ignored for
`nil` (they act on an account).
