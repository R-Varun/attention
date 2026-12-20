# Using Attention

[Build from source](../README.md#build-on-your-mac) · [Connect an MCP client](MCP.md)

## On your Mac

Put Attention.app in Applications, then launch it from Finder or Spotlight. Its icon appears in the Dock and menu bar. Right-click the Dock icon to make or find a note. Close the library to leave stickies and timers running. Click the Dock icon to show your notes again. With no open notes, the Dock opens the library.

**Hide notes** keeps your notes out of sight until you show them, including after a restart. Use **Open at Login** in the Attention menu if you want automatic startup. macOS may ask you to approve the login item.

**Quit Attention** (⌘Q) saves pending edits and closes access to cards. An optional MCP client may keep its own adapter running. Waiting notes and running timers use deadlines, so they catch up on wake or relaunch. A paused timer stays paused.

## Pick up where you left off

Choose **… → Make current** on the note you want to keep first. The current note leads the library and the grid. Only one note can be current. You can run a timer on a different note.

When you’re waiting for a reply, choose **Wait** and pick a time to check back. The note leaves the desktop and gives up its place as current. It comes back even after a restart, with the reason you wrote. It won’t take over a new choice of current note. If you need it earlier, use **⌥⌘J → Waiting → Resume**.

Choose **Resolve** to keep a dated record of a decision. If you change your mind later, open **Done** and choose **Reopen**. You can keep working without losing the earlier outcome.

## Daily use

Type directly on the note. Return moves from the title to context and then to the checklist. Shift + Return adds a line in the title or context. Changes save locally.

- Drag the empty part of the top bar to move a note. Double-click there to fold it down to the title. Drag an edge to resize. Use **Fit to content** to restore automatic height.
- Click the pin to change whether the note floats above other windows. The menu with three dots holds the glass tints, clipboard actions and archive.
- Choose **Copy as Markdown** to hand context to an assistant. **Paste as steps** turns lines, bullets and Markdown checkboxes into editable steps. Right-click a step to move or remove it.
- **Archive** puts a note away without counting it as done. You can reopen it from the library.
- **Review** collects open notes after 48 hours without an edit. Moving or folding a note leaves that clock alone. Choose **Keep** to start another 48 hours.
- Click **25 min** to start a focus timer. Right-click for other lengths. Pause or stop in place. A finished interval offers a five-minute break. Switching timers requires confirmation.

## Arrange your notes

Choose **Arrange notes** from Attention’s menu bar icon, the Dock menu, Window, the grid button in the library or a note’s **…** menu. Only open notes participate. Waiting and finished notes stay in the library.

- **Top left** and **Top right** gather notes on the chosen screen. Use the note menu for that note’s screen, or the menu bar for the screen under the pointer. Notes fill downward, then wrap into columns. Automatic arrangement continues across restarts.
- **Keep top clear** starts the grid lower down, leaving space for browser tabs and account controls. It keeps your chosen corner or starts a top-right grid. Choose it again to remove the extra space.
- **Sort by** offers last edited, oldest first, title and color. Your current note leads each sort. Editing a title doesn’t immediately re-sort the grid.
- **Fold other notes** on a sticky keeps that note open with the rest in title bars. From the menu bar, **Fold all except current** does the same for your current note. **Fold all to titles** and **Expand all** work on the whole group. The first group action defaults to the top right if you haven’t chosen a corner.
- **Minimize all notes** sends the panels to the Dock. **Restore minimized notes** brings them back. To clear the desktop across restarts, use **Hide notes** instead.
- **Restore original layout** brings back your free positions and folds. Dragging, resizing or centering a tiled note ends automatic arrangement and keeps the current positions as your new starting point.

The grid uses the available area above or beside the Dock. When space is tight, lower notes temporarily fold. If even title bars run out of space, open the library and choose **Show note** to bring one forward.

## Click behind a note

Press **⌃⌥⌘P** or choose **Click through notes** from the menu bar. Each note shows just its title and any running timer. Even a click directly on the title goes to the app underneath. The menu bar icon shows a pointer inside the paper.

Press the same shortcut, choose **Edit notes again** or click Attention in the Dock to get the controls back. Opening a note from the library, creating one or relaunching the app also restores editing. A timed return stays in click-through mode.

![A sample browser with Keep top clear and Click through notes.](images/browser.png)

## Shortcuts

| From anywhere while Attention runs | Keys |
|---|---|
| New note | ⌥⌘N |
| Find notes and decisions | ⌥⌘J |
| Toggle click-through for all notes | ⌃⌥⌘P |
| Hide or show all notes | ⌃⌥⌘H |

Use the note icon in the menu bar if a shortcut is taken. Hide notes before sharing your screen. Hiding leaves timers running and keeps returning notes out of sight until you show them again.

| In a note | Keys |
|---|---|
| New note or search | ⌘N or ⌘F |
| Fold or expand | ⇧⌘M |
| Minimize this note to the Dock | ⌘M |
| Minimize all notes to the Dock | ⌥⌘M |
| Wait | ⇧⌘W |
| Resolve | ⌘Return |

## Storage and recovery

The app keeps notes, history, positions and the current timer in `~/Library/Application Support/Attention/notes.json`. This is a plain text file. Anyone with access to the file can read the contents. Attention has no account, cloud sync, monitoring or model calls. An MCP client can send shared content to its model. Copying a note puts its text on the system clipboard. Archive and resolve retain data.

Quit before backing up or restoring that file. If reading fails, the app keeps the original and blocks writes. Restore a known good copy and choose **Retry**. A failed save leaves your edits in memory. Check disk space and permissions before retrying. A second writing process exits if another copy holds the lock on your notes. The small lock file can remain after quit. The operating system releases the lock when the process exits.
