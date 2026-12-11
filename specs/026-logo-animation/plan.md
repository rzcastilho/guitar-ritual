# Implementation Plan: Fretmonk logo animation in three places

**Branch**: `feature/026-logo-animation` | **Spec**: [spec.md](spec.md) | **Issue**: #45

## Summary

One client module draws and plays the animation. The landing page uses it from `landing.ts`, the first-sign-in welcome from a LiveView hook in the frame layout, and the practice summary from the practice engine. Two user columns hold the welcome state and the session-end preference.

## Technical decisions

- **One module, built in the client** (`assets/js/logo_animation.ts`). The practice summary is rendered in the client, so the SVG is built with the DOM from one markup constant. `mountLogoAnimation(container, {variant, label?, onDone?})` returns `{skip, destroy, done}`. `renderAt(drawing, t)` is the pure frame function used by the tests. It replaces `window.__fmSeek`.
- **Tokens.** Lines use `stroke: currentColor` and the dot and beat marks use `var(--fm-color-accent-default)`. The floor shadow is `currentColor` at low opacity. The wordmark uses `var(--fm-font-family-display)` at weight 700. The CSS sits in a `@tokens-only` block named `logo-animation`.
- **Timing.** A `requestAnimationFrame` loop on elapsed time. It is paused while `document.hidden` and stops at `T_END`. It starts after `document.fonts.ready`, because the wordmark width is measured. Reduced motion draws the end frame and finishes at once.
- **Landing (controller page).** `#landing-intro` and `#landing-intro-skip` are rendered `hidden`. `initIntro` in `landing.ts` claims `localStorage["fretmonk:landing-intro-seen"]`; if storage fails, the visit counts as a return. It then adds `.is-intro` to the hero, which makes its children transparent (opacity only, so they stay in the accessibility tree) but keeps their box, so the height is reserved and nothing shifts. Keyboard focus entering the hero's content ends the intro. The stage sits absolutely over the hero.
- **Welcome (frame pages).** It is rendered in `Layouts.frame` when `current_scope.user.welcomed_at` is nil. The `WelcomeIntro` hook focuses Skip and pushes `welcome:seen` on mount, and `FrameHooks` calls `Accounts.mark_welcomed/1`, an idempotent `update_all`. The scope is left unchanged, so the client-owned element is not removed mid-animation. While the welcome shows, the hook stops Escape from propagating, so the account menu's window-level Escape does not take focus.
- **Session end.** `data-animate-session-end` on `#practice-engine` comes from `users.animate_session_end`. The engine keeps one mark element per day and plan and reuses it across redraws. It claims `sessionStorage["fretmonk:summary-mark:<date>:<plan>"]`.
- **Preference.** `session_end_animation:set` is handled in `FrameHooks`, in the same pattern as `theme:set`. `Accounts.update_session_end_animation/2` accepts booleans only. The `SessionEndAnimationControl` hook presses the choice at once and reverts it on refusal or timeout.
- **Migration** `add_brand_animation_fields_to_users`:
  - `welcomed_at :utc_datetime` (null);
  - `animate_session_end :boolean NOT NULL DEFAULT true`;
  - existing users are backfilled with `welcomed_at = inserted_at`.
- **E2E.** `playwright.config.ts` presets the landing key for every spec, and `signIn` dismisses the welcome. `logo-animation.spec.ts` clears the storage state and signs in without dismissing.

## Deviation from the issue

- Under reduced motion, the landing page shows no intro, rather than a still lockup in the hero. The top bar already shows the still lockup, and adding a static one would change the hero's layout. This is recorded in `05-brand.md` §3.2.

## Constitution check

- V (accessible, bilingual): Skip is a real button, Escape works, focus is managed, reduced motion is honoured, and every string comes from gettext or the client catalog (en, pt-BR).
- VIII (design system): tokens only (checked by `stylesheet_tokens_test.exs`), and the docs are updated in the same change.
