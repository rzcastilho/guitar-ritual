# Tasks: Fretmonk logo animation in three places

**Input**: [spec.md](spec.md), [plan.md](plan.md)

## Phase 1: Foundation

- [X] T001 Port the geometry and timeline into `assets/js/logo_animation.ts` (`createDrawing`, `layout`, `renderAt`, `mountLogoAnimation`, `full`/`short`)
- [X] T002 [P] Add the `logo-animation` tokens-only CSS block in `assets/css/app.css`
- [X] T003 Migration `add_brand_animation_fields_to_users`; `User` fields; `Accounts.mark_welcomed/1` and `Accounts.update_session_end_animation/2`
- [X] T004 [P] Vitest `assets/test/logo_animation.test.ts`

## Phase 2: User Story 1, landing first visit

- [X] T005 `#landing-intro` and `#landing-intro-skip` in `page_html/landing.html.heex`; `initIntro` in `assets/js/landing.ts`
- [X] T006 [P] Vitest in `assets/test/landing.test.ts`; ExUnit in `test/fretmonk_web/landing_test.exs`

## Phase 3: User Story 2, first sign-in welcome

- [X] T007 `welcome_intro/1` in `Layouts.frame`; `welcome:seen` in `FrameHooks`; `assets/js/welcome_intro.ts` registered in `app.ts`
- [X] T008 [P] ExUnit `test/fretmonk_web/live/welcome_intro_test.exs`; Vitest `assets/test/welcome_intro.test.ts`
- [X] T009 `dismissWelcome` in `e2e/support/auth.ts`; landing key preset in `e2e/playwright.config.ts`

## Phase 4: User Story 3, session end

- [X] T010 `data-animate-session-end` on `#practice-engine`; `mark` slot in `renderSummary`; `summaryMarkView` in `engine.ts`
- [X] T011 Account menu control, `session_end_animation:set` in `FrameHooks`, `assets/js/session_end_animation.ts`
- [X] T012 [P] Vitest in `assets/test/practice_engine.test.ts`; ExUnit in `test/fretmonk_web/live/account_menu_test.exs` and `test/fretmonk/accounts_test.exs`

## Phase 5: Polish

- [X] T013 Strings: gettext (`landing.intro.skip`, `welcome.skip`, `welcome.continue`, `account.session_end_animation.*`), client catalog (`session_end_animation.announce.*`), `docs/system-design/strings.*.json`
- [X] T014 Docs: `05-brand.md` §3, `06-screens.md` §3, `02-components.md` §6.3
- [X] T015 E2E `e2e/tests/logo-animation.spec.ts`; full suite; `mix precommit`

### Pre-merge manual verification

- Watch the three uses at full speed in dark and light themes, at 375 px and 1440 px.
- Run Lighthouse on `/` in a clean profile, before and after: CLS and TTI must not regress.
- Screen reader pass: the landing intro and the welcome announce "Fretmonk" once, and the session-end mark is silent.
