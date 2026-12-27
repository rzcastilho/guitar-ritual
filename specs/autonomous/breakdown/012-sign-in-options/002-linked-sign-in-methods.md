# 012-sign-in-options / 002 — Several ways into the same account

**Source:** [§ Order of work before charging](../../feature-map-and-pro-split.md#order-of-work-before-charging)

**Prerequisites:** 012-sign-in-options/001-email-sign-in.

## Prompt

> A user who loses access to their Google account should not lose their exercises, history or, later, a paid subscription. A "Sign-in methods" screen in the account menu lists the ways into the account, Google and email, with the address of each and the date it was added. The user can add the missing one: adding Google goes through Google's own sign-in, and adding email requires opening a link sent to that address. They can remove a method as long as one remains. From then on any connected method opens the same account. A person who signs in by email with an address that already belongs to a Google account can now, after proving they own both, connect the two instead of being turned away.
>
> Scenarios: when a user adds an email address and confirms it, signing out and signing in by email opens the same exercises and plans. When a user tries to remove their only method, it is refused with an explanation. When a method being added already belongs to a different Fretmonk account, it is refused, nothing is merged and both accounts stay as they were. When a method is added or removed, a message goes to the account's other known addresses, so that a stranger's change is noticed. When a user removes a method, sessions already open on other devices are signed out. When a user deletes the account, all its sign-in methods are erased and can be used to create a new account.

## Scope boundary

Does not include merging the content of two existing accounts, recovering an account with no working method, or two-step verification.

## Open questions

- Q-3 also asks what happens to someone who has already lost their only method. That stays a manual support case.
