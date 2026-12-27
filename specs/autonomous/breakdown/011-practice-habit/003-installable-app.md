# 011-practice-habit / 003 — Install Fretmonk on the device

**Source:** [§ What the code says about monetization](../../feature-map-and-pro-split.md#what-the-code-says-about-monetization), [§ Pro candidates not built yet](../../feature-map-and-pro-split.md#pro-candidates-not-built-yet)

**Prerequisites:** 008-design-system/001-foundations-and-shell.

## Prompt

> Guitarists practice with a phone or tablet on the music stand, and opening a browser tab each time gets in the way. Fretmonk can now be installed from the browser on a phone, tablet or computer: it gets its own icon and name, and opens in its own window, without the browser's bars, on today's practice. An "Install app" entry in the account menu appears where the device supports it and starts the device's own installation step; where installation is a manual step of the browser, the entry explains it in a few words. The installed app is the same product, with the same account, language and theme, and it stays up to date by itself. While a practice session is running, the screen stays on. Installing is free for everyone.
>
> Scenarios: when a signed-in user installs Fretmonk and taps its icon, today's practice opens in its own window with the Fretmonk icon and name. When a signed-out person opens the installed app, they see the sign-in screen and, after signing in, today's practice. When Fretmonk is already installed and open as an app, the "Install app" entry does not appear. When a new version is released during a practice session, the session is not interrupted and the new version takes over the next time the app is opened. When the device does not allow the screen to be kept on, practice works as before, without an error.

## Scope boundary

Does not include app stores, notifications pushed to the device, or opening the app with no connection (004).
