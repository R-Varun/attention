<picture>
  <source media="(prefers-color-scheme: dark)" srcset="Artwork/Logo-dark.svg">
  <img src="Artwork/Logo.svg" width="212" alt="Attention">
</picture>

Sticky notes for macOS that come back when you’re ready to pick up the work.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/desk-dark.png">
  <img src="docs/images/desk.png" alt="A pinned note asks whether to ship a new checkout. A timer is running, one of two checks is done, and two other notes are folded down to their titles.">
</picture>

[Build on your Mac](#build-on-your-mac) · [Shortcuts and everyday use](docs/GUIDE.md) · [Optional MCP setup](docs/MCP.md) · [MIT license](LICENSE)

## Why I made it

I’ll ask Codex to run a check, switch to a draft for another project and get a reply about something I put aside yesterday. I can usually find the work again. What I lose is the question I was trying to answer when I left.

I wanted that question to sit in the corner of my screen. When I can’t do anything about it, I want it out of the way until I can.

I built Attention for my own Mac and keep it here so I can maintain it in the open. If you tend to have several things in flight and only one you can actually move forward, you might find it useful too.

## How I use a note

Take the checkout question above.

1. **Write down what would change the decision.** I’d keep the old checkout if errors went up on mobile. That goes right under the question, along with two things to check.
2. **Leave a way back.** While the phone test runs, I choose **Wait**, write “Mobile test results” and set the note to return in 15 minutes. The note leaves my screen. When it comes back, the reason comes with it.
3. **Save the answer.** I choose **Resolve** and write down what I decided and why. Next time someone asks, I can search for “checkout” with **⌥⌘J**. Reopening the note keeps that earlier decision in the history.

<details>
<summary>See the saved decision in the library</summary>

![The Done view shows the decision to keep the old checkout, the reason and the two completed checks.](docs/images/decisions.png)

</details>

## A few things I care about

- **A line is enough.** “Book the train home” and a decision spanning several projects both fit on a sticky. Steps are optional. Ticking the last one leaves the decision to me.
- **A reminder should earn its space.** I keep one note expanded and fold the rest. After two quiet days a note shows up in Review, where I can keep it or put it away.
- **The browser still needs its corner.** I can leave room for the account menu or press **⌃⌥⌘P** to click through every note. The titles and timer stay visible. The same keys bring the controls back.
- **Sharing is a choice.** Notes live in a local file on my Mac. There’s no account, activity tracking or built-in AI service. I can copy a note as Markdown or explicitly share selected notes with a [local MCP client](docs/MCP.md).

<details>
<summary>See the two ways to keep browser controls within reach</summary>

![A sample browser with the full sticky below its toolbar on the left and a click-through title with a timer on the right.](docs/images/browser.png)

</details>

## Build on your Mac

You’ll need **macOS 26 or later** and **Xcode 26 or later** with Swift 6.2 or newer. Open Xcode once to finish setup. There are no third-party packages.

```sh
git clone https://github.com/R-Varun/attention.git
cd attention
scripts/build-app.sh
open dist/Attention.app
```

This builds a locally signed app. To keep it, quit Attention and drag `dist/Attention.app` into Applications. I’m sharing the source for now. There’s no notarized installer.

Press **⌥⌘N** to write a note. The menu bar icon has the same commands if a shortcut is taken. To try the examples without opening your own notes, run `open -n dist/Attention.app --args --sample`.

[Everyday use and backups](docs/GUIDE.md) · [How it works](docs/ARCHITECTURE.md) · [Build and test](docs/DEVELOPMENT.md) · [GitHub Actions](https://github.com/R-Varun/attention/actions/workflows/macos.yml)
