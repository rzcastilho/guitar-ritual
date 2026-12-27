# 012-sign-in-options / 001 — Sign in with email

**Source:** [§ Feature map](../../feature-map-and-pro-split.md#feature-map), [§ Order of work before charging](../../feature-map-and-pro-split.md#order-of-work-before-charging)

**Prerequisites:** 001-mvp/002-google-sign-in, 011-practice-habit/002-practice-reminders (email sending).

## Prompt

> Not everyone has, or wants to use, a Google account, and nobody should have to pay for something they could lose along with one. The sign-in screen now offers a second way in: type an email address and receive a message with a link that signs you in, with no password to create or remember. The link works once and expires after 15 minutes. The first sign-in with a new address creates the account and asks for a display name, which other people see on published plans; the email is never shown to anyone. Everything else, such as returning to the page the person wanted, staying signed in, signing out, export and account deletion, works as it does with Google.
>
> Scenarios: when a person asks for a link and opens it within 15 minutes, they are signed in and taken to the page they originally wanted. When the link is expired or already used, a page says so and offers to send another. When someone asks for a link, the answer on screen is the same whether or not the address has an account. When a person opens a link for an address that already belongs to an account created with Google, no second account is created; they are told to continue with Google. When the link is opened on a different device from the one that asked for it, that device is signed in only after a confirmation press. When too many links are requested for one address or from one place, further requests are refused for a while, with a clear message.

## Scope boundary

Does not include passwords, Apple or other providers, or connecting two sign-in methods to one account (002).

## Open questions

- Q-3: the source leaves email or Apple open. Email is proposed because it covers everyone and needs no other company's account; Apple can follow later.
- The project's constitution names Google as the only identity provider. It needs an amendment before this file runs (see Manual items in the README).
