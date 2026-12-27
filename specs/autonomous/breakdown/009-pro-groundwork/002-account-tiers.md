# 009-pro-groundwork / 002 — Account tiers and one source for limits

**Source:** [§ Bottom line](../../feature-map-and-pro-split.md#bottom-line), [§ What the code says about monetization](../../feature-map-and-pro-split.md#what-the-code-says-about-monetization), [§ Proposed split for built features](../../feature-map-and-pro-split.md#proposed-split-for-built-features), [§ Order of work before charging](../../feature-map-and-pro-split.md#order-of-work-before-charging)

**Prerequisites:** 001–007 delivered; 009-pro-groundwork/001-honest-free-promise.

## Prompt

> Fretmonk will have two tiers, Free and Pro, and what an account may do must depend on its tier instead of being the same for everyone. This slice gives every account a tier and one place that answers "what may this account do?", used by every screen and every check. All existing and new accounts are on Pro, and Pro keeps today's limits, so nobody loses or notices anything: 100 plans, 3 active plans, 20 video clips and 20 audio links per exercise, 8 tablature variations per exercise, no limit on exercises, takes kept on the device or history. Safety limits that protect the product, such as 30 blocks a day, 16 measures per tablature, 2 minutes per take and 5 publications in 24 hours, are the same in both tiers.
>
> The Free values are recorded in the same place but apply to nobody yet: 30 own exercises, 3 plans, 1 active plan, 3 video clips per exercise, 1 tablature per exercise, 1 kept take per exercise and the last 4 weeks of history. Free also marks these as not included: clip and audio speed control, adding backing audio, the speed trainer, Note Reader, and creating or editing fretboard regions, CAGED shapes and manual drawings. The user's data export states the account's tier.
>
> Scenarios: when a user with 3 active plans tries to activate a fourth, it is refused with the same message as before, and the number in it comes from their tier. When a new person signs up, their account is on Pro. When a user exports their data, the account section includes the tier "pro". When someone alters a request to claim another tier or a higher limit, it has no effect, because the product decides from the stored account.

## Scope boundary

Does not include any way to move an account to Free, any lock or upgrade message, or billing; those are in 013-pro-subscription.

## Open questions

- The Free numbers are starting points to test, and 009-pro-groundwork/003 supplies the evidence. Changing one must need a change in one place only.
