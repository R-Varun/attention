<picture>
  <source media="(prefers-color-scheme: dark)" srcset="Artwork/Logo-dark.svg">
  <img src="Artwork/Logo.svg" width="212" alt="Attention">
</picture>

I juggle a lot of priorities. I wanted to keep track of them all and still have **one thing right in front of me**. So I made a sticky notes app for my Mac.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/desk-dark.png">
  <img src="docs/images/desk.png" alt="A pinned note marked Current asks whether to ship a new checkout. Two other notes are folded down to their titles.">
</picture>

[Build on your Mac](#build-on-your-mac) · [Shortcuts](docs/GUIDE.md#shortcuts) · [Connect Codex](docs/MCP.md) · [MIT license](LICENSE)

## How I use a note

I keep one sticky per effort. Figuring out whether to ship the new checkout might take a Slack thread, two pull requests on GitHub and a test run in Codex. I want one place to see where I left off and what I’m waiting on.

Choosing **Make current** is my way of saying, “This is what I’m working on right now.” I pin that note above my other windows and fold the rest down to their titles. It stays in sight as I switch apps.

If I’m blocked, **Wait** lets me pick a time for the note to come back. I use **Resolve** to jot down what I decided and why. I can find it later with **⌥⌘J**.

<details>
<summary>See the saved decision</summary>

![The Done view shows why I kept the old checkout and the two checks I ran.](docs/images/decisions.png)

</details>

<details>
<summary>What if a sticky gets in the way?</summary>

I usually leave room for the browser toolbar with **Keep top clear**. If I need to click something behind a note, **⌃⌥⌘P** lets me click right through it. The title and timer stay visible. Press the same keys again to edit.

![A browser with room above the sticky on the left and a click-through title on the right.](docs/images/browser.png)

</details>

## Build on your Mac

You’ll need **macOS 26 or later** and **Xcode 26 or later** with Swift 6.2 or newer. Open Xcode once to finish setup.

```sh
git clone https://github.com/R-Varun/attention.git
cd attention
scripts/build-app.sh
open dist/Attention.app
```

Press **⌥⌘N** to write your first note. To keep the app, quit Attention and drag `dist/Attention.app` into Applications. This is a local build. There’s no notarized installer.

Notes stay on your Mac. Sharing with Codex or another MCP client is optional and off by default.

[Everyday use and backups](docs/GUIDE.md) · [How it works](docs/ARCHITECTURE.md) · [Build and test](docs/DEVELOPMENT.md) · [GitHub Actions](https://github.com/R-Varun/attention/actions/workflows/macos.yml)
