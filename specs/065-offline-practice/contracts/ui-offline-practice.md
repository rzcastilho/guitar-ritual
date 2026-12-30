# Contract: UI changes (practice screen offline, offline notice, sign-out warning)

No new route or screen. Screens changed, with their design references (Principle VIII):

| Screen | Picture | Builds from |
|---|---|---|
| Practice session `/practice` (offline start) | `docs/system-design/screens/session.png`, `states.png` | 03 §5–15, §26 (offline banner, pending form), §31; 02 §8 (notices); 04 §3.1–3.2, §5.3 |
| Offline `/offline` (shell) | none; layout in `06-screens.md` section 8 | 03 §26; 04 §3.1; 02 §2.1 (text link / primary button) |
| Account menu (top bar) | `docs/system-design/screens/states.png` (menu); 063 composition in `06-screens.md` | 02 §8 (inline warning), the two-press pattern of 02 (armed delete), 03 §26 |

## Practice screen, kept-plan mode

- `#practice-plan-from` — `<p>` directly below the offline banner, `role="status"` not used (static);
  text `practice.offline.plan_from` = "Plan from {when}" / "Plano de {when}", `{when}` from
  `formatConfirmedAt`. Muted text token, no accent. Absent on the live plan; removed when the live plan
  replaces the kept one (announced politely through `#practice-status`:
  `practice.offline.plan_updated`).
- `#practice-media-offline-<block_id>` — neutral notice (02 §8) in the place of the video and audio
  list: `practice.offline.media` = "Videos and linked audio need a connection. They come back when you
  are online." Replaced in place by the player on reconnect.
- `#practice-alert` gains `practice.offline.not_kept` ("This entry could not be kept on this device.
  Free some space or reconnect before closing the page.") and `practice.offline.refused` ("An entry
  could not be saved.") shown once.
- Everything else (blocks, tools, pending form "not saved yet", waiting-to-sync tag) unchanged.

## Offline notice

- `#offline-notice` keeps heading, body and `#try-again`.
- `#offline-notice-back-to-practice` — primary button (`.primary-button`, the page's only accent
  fill), `offline.notice.back_to_practice` = "Back to today's practice" / "Voltar à prática de hoje",
  `href="/practice"`. Only when a kept plan covers today.

## Sign-out warning (account menu)

- Press 1 on `#sign-out` with N > 0 pending facts of the owner → `#sign-out-warning` replaces the
  button in place (no dialog): text `account.sign_out.pending_warning` with plural forms ("{count}
  entry is not saved yet…" / "{count} entries are not saved yet. They will be lost if you sign out
  now. Wait for the connection, or sign out anyway."), `#sign-out-confirm` (danger outline, armed
  state: the only place the danger colour appears) "Sign out anyway" / "Sair mesmo assim", and
  `#sign-out-cancel` "Stay signed in" / "Continuar conectado". Focus moves to the warning text;
  Escape or `#sign-out-cancel` restores the button and focus. Closing the menu disarms it.
- N = 0 → one step, as delivered.

## Accessibility (FR-027)

Keyboard operable with visible focus; accessible names from the visible text; state changes announced
politely via the existing live regions; targets ≥ 44 px; no overflow from 320 to 1920 px; every text
in the client catalog (`assets/js/i18n/locales`) and Gettext (`priv/gettext`), PT and EN, plurals
through the catalog.

## Design system documentation (FR-028)

Same change updates: `06-screens.md` rows "Practice session" and "Offline" (new states:
kept-plan mode, media offline notice, back-to-practice link) and the account menu composition (sign-out
warning); `03-domain-components.md` §26 (offline states) with the "Plan from" line and the
sign-out warning; `strings.en-US.json`/`strings.pt-BR.json` with the new keys.
