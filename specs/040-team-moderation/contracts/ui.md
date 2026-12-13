# Contract: Author-facing UI

**Feature**: `040-team-moderation` | Decisions: research R-14 – R-16

No new route. Two screens change, one screen's entry rule changes. Every string is a gettext key
with PT and EN texts (R-15). Nothing on these screens reads moderation records, reasons, reports or
team identities.

## 1. Plan screen — `/plan/:id` (`FretmonkWeb.PlanLive`, `PlanComponents.plan_header/1`)

Input: `@publish = %{block_count, publication_id, status, changed?}` from
`Publications.publish_state/2`.

When `@publish.status == :withdrawn_by_team`, in the header aside, before the "Practice today"
action:

```heex
<.notice id="plan-team-withdrawn" kind={:neutral} role="status">
  <:title>{gettext("plan.team_withdrawn.title")}</:title>
  {if @publish.changed?,
     do: gettext("plan.team_withdrawn.can_publish"),
     else: gettext("plan.team_withdrawn.change_first")}
</.notice>
```

| Element | DOM id | Shown when |
|---|---|---|
| Notice | `#plan-team-withdrawn` | status `withdrawn_by_team` |
| Publish link | `#plan-publish` (link to `/plan/:id/publish`) | status `withdrawn_by_team`, `changed?`, `block_count > 0` |
| Disabled publish + hint | `#plan-publish` (disabled), `#plan-publish-hint` | status `withdrawn_by_team`, `changed?`, `block_count == 0` |
| Published tag, unpublished-changes tag, view link, update, withdraw | `#plan-published`, `#plan-unpublished-changes`, `#plan-published-link`, `#plan-update-publication`, `#plan-withdraw` | never for `withdrawn_by_team` |

States to build and test: team-withdrawn before a counted change (notice, no publish action);
team-withdrawn after a counted change (notice with "can publish" text and the publish action);
after restore or republish (notice gone; existing published marks).

The plan's own edits (blocks via the existing hook, exercise saves) re-read `publish_state/2` where
038 already refreshes the "Unpublished changes" tag, so the notice text and publish action update
without reload in the same places.

## 2. My plans — `/plans` (`FretmonkWeb.PlansLive`)

In the row's tag list (where `#plans-published-<id>` sits):

```heex
<li :if={team_withdrawn?(@row)} id={"plans-team-withdrawn-#{@row.id}"} class="tag">
  {gettext("plan.team_withdrawn.tag")}
</li>
```

`published?/1` stays false for the row, so no "Published" or "Unpublished changes" tag and the
delete confirmation does not say it withdraws a publication.

## 3. Publish plan — `/plan/:id/publish` (`FretmonkWeb.PublishPlanLive`)

Mount accepts `status: :withdrawn_by_team` with `changed?: true` and `block_count > 0` for
`:new`; the form is prefilled from the publication (title, description, level, topics). Otherwise
a `withdrawn_by_team` plan redirects to `/plan/:id` as today. A confirm whose content equals the
withdrawn snapshot (author reverted in another tab) is answered with the existing
`publish.error.withdrawn_by_team` message and nothing changes.

## 4. Gallery — unchanged behaviour, regression only

`/gallery`, search and filters exclude the publication; `/gallery/publications/:id` shows the
existing "plan not available" state; copy answers "plan no longer available". No notice, tag or
other trace of moderation.

## 5. Accessibility

- Notice: `role="status"` (polite), title in weight 600 then the explanation (02 §8); icon
  decorative; information in text, not color.
- Tag is text. Publish action keeps its 44-point target and visible focus.
- Checked at 320 and 1440 points, both themes, by the conformance audit entries for `/plan/:id`
  and `/plans` with the team-withdrawn state.

## 6. Catalog keys

| Key | en-US | Placeholder rules |
|---|---|---|
| `plan.team_withdrawn.title` | Publication withdrawn by the team | none |
| `plan.team_withdrawn.change_first` | Change the plan's week or blocks before you can publish it again. | none |
| `plan.team_withdrawn.can_publish` | You changed the plan, so you can publish it again. | none |
| `plan.team_withdrawn.tag` | Withdrawn by the team | none |

Portuguese texts are written in `priv/gettext/pt_BR/LC_MESSAGES/default.po` and
`docs/system-design/strings.pt-BR.json`.
