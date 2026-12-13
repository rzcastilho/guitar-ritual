# Contract: UI (Published plan screen)

Route unchanged: `live "/gallery/publications/:id", GalleryPlanLive, :publication` in the
signed-in `live_session` (signed-out visitors are redirected to sign-in by the existing
`on_mount`, FR-016). No new route. `/gallery/plans/:key` (team plans) and the exercise routes
never render the report control.

## 1. Assigns added to `FretmonkWeb.GalleryPlanLive`

| Assign | Values | Set by |
|---|---|---|
| `report` | `:closed` \| `:open` \| `:sent` | `handle_params` (`:sent` when `Reports.reported?/2`), events |
| `report_form` | `Phoenix.HTML.Form` from `Reports.change_form/1` | `open_report`, `validate_report`, `send_report` |
| `report_notice` | `nil` \| `:received` | `send_report` success or duplicate |
| `report_error` | `nil` \| string (rate-limit, failed) | `send_report` |

`report` resets to `:closed` on every `handle_params` for a publication the user has not
reported.

## 2. Visibility

| Condition | Header aside renders |
|---|---|
| `plan.kind != :community` (team plan) | nothing (FR-001) |
| `plan.own?` | nothing (FR-001) |
| reported by the user | tag `#gallery-report-sent` "Report sent" (not focusable, not a button) |
| otherwise | outline button `#gallery-report-button` "Report", `aria-expanded`, `aria-controls="report-panel"` |

## 3. Events (all ignored unless the plan is a community publication not owned by the user)

| Event | Params | Effect |
|---|---|---|
| `open_report` | — | `report: :open`, fresh form; focus `#report-panel-heading` (`JS.focus`). |
| `cancel_report` | — | `report: :closed`; nothing written; focus `#gallery-report-button`. |
| `validate_report` | `%{"report_form" => params}` | Re-validate for the remaining-characters line and field errors (errors shown only after a submit attempt). |
| `send_report` | `%{"report_form" => params}` | `Reports.submit/4` with the route id and `url(~p"/gallery/publications/#{id}")`. |

`send_report` outcomes:

| Result | UI |
|---|---|
| `{:ok, %Report{}}` / `{:ok, :already_reported}` | panel closes; `report: :sent`; neutral notice `#report-received` (`role="status"`, focus moves to it): "Report received — the team will review this plan" + "The plan stays visible until the team decides." |
| `{:error, changeset}` | panel stays; field messages + `#report-form-error` (`role="alert"`) above the actions; reason and comment kept. |
| `{:rate_limited, {:minutes \| :hours, n}}` | panel stays; `#report-form-error` with the wait message; input kept. |
| `{:error, :unavailable}` | panel closes; plan replaced by the existing unavailable state with "This plan is no longer available" (`plan: nil`). |
| `{:error, :not_found}` | nothing written; panel closes; no message (forged request on own plan). |
| `{:error, :failed}` | panel stays; `#report-form-error` "Couldn't send the report. Try again."; input kept. |

## 4. DOM ids (for ExUnit and Playwright)

`gallery-report-button`, `gallery-report-sent`, `report-panel`, `report-panel-heading`,
`report-form`, `report-reason` (fieldset), `report-reason-<code>` (each radio),
`report-comment` (textarea), `report-comment-remaining`, `report-form-error`,
`report-send`, `report-cancel`, `report-received`.

## 5. Composition (03 §21–22, 02 §1.1, §2.1, §3, §5, §8)

- Header aside: primary "Copy to my account" (unchanged), then outline "Report" (02 §1.1 outline,
  44-point target) or the outline tag "Report sent" (02 §8 tag).
- `#report-panel`: card (02 §5) directly below the page header, heading `h2` "Report this plan",
  sentence "Your report goes to the Fretmonk team. The author is not told who reported."
- `#report-reason`: fieldset + legend "Reason", four radios skinned as toggle chips (02 §2.1;
  selected = `bg.selected` + `accent.default` border), wrapping, none preselected.
- `#report-comment`: text area (02 §3), label "Comment (optional)", three rows; under it
  `#report-comment-remaining` (13, `text.tertiary`, `aria-live="polite"`); turns `text.danger`
  plus the text message when over the limit (never color alone).
- Actions: outline "Cancel", secondary "Send report" (`phx-disable-with`). No accent fill is
  added: the page keeps one accent control ("Copy to my account").
- `#report-received`: neutral notice (02 §8) in place of the panel.
- Every style from `--fm-*` tokens; no new token expected. New CSS classes live in
  `assets/css/app.css` next to the gallery rules.

## 6. Catalog keys (gettext `default` domain, PT and EN)

| Key | EN text |
|---|---|
| `report.action` | Report |
| `report.sent` | Report sent |
| `report.panel.title` | Report this plan |
| `report.panel.intro` | Your report goes to the Fretmonk team. The author is not told who reported. |
| `report.reason.legend` | Reason |
| `report.reason.inappropriate_content` | Inappropriate content |
| `report.reason.copyright` | Copyright infringement |
| `report.reason.broken_or_malicious_link` | Broken or malicious link |
| `report.reason.other` | Other |
| `report.comment.label` | Comment (optional) |
| `report.comment.remaining` / `.other` | %{count} character left / %{count} characters left |
| `report.comment.over` / `.other` | %{count} character over the limit / %{count} characters over the limit |
| `report.send` | Send report |
| `report.cancel` | Cancel |
| `report.error.reason_required` | Choose a reason for the report. |
| `report.error.comment_too_long` | The comment can have at most %{max} characters. Shorten it and send again. |
| `report.error.rate_limited_minutes` / `.other` | Reports are limited. You can send another in %{count} minute / %{count} minutes. |
| `report.error.rate_limited_hours` / `.other` | Reports are limited. You can send another in %{count} hour / %{count} hours. |
| `report.error.failed` | Couldn't send the report. Check your connection and try again. |
| `report.error.unavailable` | This plan is no longer available. |
| `report.received.title` | Report received — the team will review this plan |
| `report.received.body` | The plan stays visible until the team decides. |

Portuguese texts go to `priv/gettext/pt_BR/LC_MESSAGES/default.po`; the catalog parity test
must pass. Mirror keys in `docs/system-design/strings.{en-US,pt-BR}.json` if that file lists the
published-plan strings.
