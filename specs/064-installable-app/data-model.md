# Data model: Install Fretmonk on the device (064)

**No database change.** No table, column, migration, Oban job or stored preference is added
(FR-019, spec "Key Entities": nothing about the installed app is stored on the server). The three
entities of the spec are transient client state or static, build-time values.

## 1. App manifest (static, server-built)

Built by `FretmonkWeb.AppManifest` at compile time from `docs/system-design/tokens.json`
(`@external_resource`), served as JSON (see [contracts/app-manifest.md](contracts/app-manifest.md)).

| Field | Value | Rule |
|---|---|---|
| `id` | `"/"` | stable identity of the installed copy |
| `name`, `short_name` | `"Fretmonk"` | invariant in PT and EN (FR-001) |
| `start_url` | `"/practice"` | today's practice (FR-002) |
| `scope` | `"/"` | whole product (FR-002) |
| `display` | `"standalone"` | no browser bars (FR-002) |
| `orientation` | absent | not locked (FR-002) |
| `background_color`, `theme_color` | dark `color.bg.page` | from tokens, never a literal in code (Principle VIII) |
| `icons` | 4 entries, below | each file exists with the declared size |

Icons (`priv/static/images/app/`): `icon-192.png` (192×192, `any`), `icon-512.png` (512×512, `any`),
`icon-maskable-512.png` (512×512, `maskable`, symbol inside the central 80 % circle on dark
`color.bg.page`); plus `apple-touch-icon-180.png` (180×180), linked from the layout, not the manifest.

## 2. Window color (per page render)

Derived from the theme preference already stored on the account (`Fretmonk.Accounts.theme/1`) or
none for visitors. No new field.

| Preference | `<meta name="theme-color">` rendered |
|---|---|
| `dark` | one tag, dark `color.bg.page` |
| `light` | one tag, light `color.bg.page` (`tokens.light.json`) |
| `system` / visitor | two tags with `media="(prefers-color-scheme: dark)"` and `(light)` |

Client switch (`theme.ts`): the same three shapes, rewritten in place.

## 3. Install entry (client memory only)

Module state in `assets/js/install_app.ts`, reset by every full page load, never sent or saved.

| Field | Type | Meaning |
|---|---|---|
| `deferred` | `BeforeInstallPromptEvent \| null` | the browser's offer, kept from `beforeinstallprompt` |
| `installedThisLoad` | boolean | `appinstalled` fired in this page load |
| `expanded` | boolean | manual explanation open |

Derived mode (state machine):

```text
standalone OR installedThisLoad  -> hidden
deferred != null                 -> prompt
otherwise                        -> manual

prompt --choose--> browser dialog --accepted--> (appinstalled) hidden
                                  --dismissed--> deferred = null -> manual (until a new offer)
manual --choose--> expanded = !expanded
manual --beforeinstallprompt--> prompt
any --menu closed / Escape--> expanded = false
```

## 4. Screen-on request (client memory only)

`ScreenWake` in `assets/js/practice/wake_lock.ts`, owned by one `PracticeEngine` instance.

| Field | Type | Meaning |
|---|---|---|
| `wanted` | boolean | last value from `screenWakeWanted(session, running)` |
| `sentinel` | `WakeLockSentinel \| null` | the active lock, null after release by the device |
| `pending` | boolean | a request is in flight (no duplicates) |

`screenWakeWanted(session, running)` (pure, `session.ts`): true iff `viewOf(session) === "session"`
and (`running` or any block is completed or has `remainingMs` below its duration). False for no
session (rest / no plan), the summary, and a day where nothing was started.

Transitions: `want(true)` and visible -> request; `release` event -> `sentinel = null`;
`visibilitychange` to visible and `wanted` -> request again; `want(false)` / `destroy()` / `pagehide`
-> release. Any rejection -> stays `null`, no message.
