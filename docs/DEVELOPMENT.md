# Building and testing

Attention uses Swift Package Manager, AppKit and SwiftUI. Use a Mac running macOS 26 or later with the full Xcode 26 or later and Swift 6.2 or newer. The app has no package dependencies. The integration test uses Python 3 and its standard library.

## Try it without your own notes

From the repository root, run these commands.

```sh
scripts/build-app.sh
open -n dist/Attention.app --args --sample
```

Sample mode keeps a temporary notebook in memory, skips the global shortcuts and leaves the usual notes file alone. Quit to discard the sample changes. A normal launch uses your personal notebook.

Add `--light` or `--dark` for a specific appearance, `--long` for a long note or `--library` for the library. To review a note in the background without taking clicks or typing focus, use `open -g -n dist/Attention.app --args --sample --preview`.

## Run the same checks as CI

Run in a logged-in Mac session. The window tests need AppKit and a display.

```sh
swift test
swift test -c release
scripts/build-app.sh
python3 scripts/test-mcp.py
scripts/package-app.sh
```

- The [core tests](../Tests/NoteCoreTests) cover the file format, timers, desktop geometry and transitions between open, waiting, done and archived.
- The [app tests](../Tests/AttentionTests) cover editing, lifecycle, access choices and where macOS routes a click. The click test uses windows behind the desktop on a shared Mac and floating windows on the isolated GitHub runner. It never generates mouse events.
- The [MCP test](../scripts/test-mcp.py) launches the built app and helper with temporary sample data. It checks reads, updates, conflicts, privacy scopes and shutdown. It doesn’t require Codex or an account.
- The [packaging check](../scripts/package-app.sh) verifies both executables, the icon resources and the local signature, then extracts the ZIP and checks the signature again.

The [macOS workflow](../.github/workflows/macos.yml) runs on pull requests and pushes to `main`. Pushes and manual runs keep an ad hoc signed build for seven days. These builds are for testing on the runner’s architecture. This project distributes source without a Developer ID signature or notarized installer.

## Things I check by hand

1. In the sample app, fold and expand a note at the same spot. Check that the pin stays put.
2. Set a note aside, then find it in Waiting. Resume it, resolve it, and reopen it. Look for the earlier decision in Done.
3. Try **Keep top clear** and **Click through notes** above a browser. Verify that a click on the title reaches the page, then restore editing from the Dock.
4. Check a long note, both appearances and a smaller display. Confirm that the original layout returns after tiling.

If you report an issue, use sample notes and include your macOS version and what you expected. Keep personal notes, local configuration and real desktop screenshots out of reports.
