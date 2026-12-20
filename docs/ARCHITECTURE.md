# How Attention works

One Mac app owns the notes. Each floating window and the searchable library read from the same [notebook](../Sources/Attention/Notebook.swift). The menu bar and Dock stay available when the library closes.

## One note, several states

A [note](../Sources/NoteCore/Model.swift) can be a single line, a decision or an effort with several steps. No project or category is required. One open note can be current. The focus timer can belong to a different open note.

[Wait, archive and resolve](../Sources/NoteCore/BookTransitions.swift) clear the current selection and timer if they belong to that note. A waiting note returns with its blocker and leaves the newer selection alone. Resolving stores a dated copy, so reopening and changing the live note preserves the earlier decision.

## Windows and time

[AppKit panels](../Sources/Attention/Panel.swift) host [SwiftUI notes](../Sources/Attention/StickyView.swift). The stored position uses the panel’s top edge so folding and expanding keep the same click target. Moving, folding and tinting leave content revisions and review dates alone.

The [grid](../Sources/NoteCore/NoteGrid.swift) tries narrower columns and shorter editors before folding the remaining notes. The library keeps any overflow reachable. The [desktop settings](../Sources/Attention/Desktop.swift) remember the display, corner, order, top clearance and original folds. Free positions remain in the notebook until a manual move or resize releases the grid.

Click-through mode uses [AppKit’s mouse event handling](https://developer.apple.com/documentation/appkit/nswindow/ignoresmouseevents). The panel gives up clicks and keyboard focus. Only the title and timer are drawn. There’s no cursor tracking, event forwarding or browser integration.

[WakeSchedule](../Sources/Attention/WakeSchedule.swift) chooses the next return, review threshold or countdown update. Sleep, wake and clock changes trigger a fresh check against wall time. With no work due, there is no repeating timer.

## Storage and privacy

The app holds a [file lock](../Sources/NoteCore/BookLease.swift) while using the personal notebook. The lock lives next to the [JSON file](../Sources/NoteCore/BookFile.swift) so it survives atomic replacement. Losing focus, sleep and normal quit flush pending edits. A read error blocks writes until the file can be loaded again. Sample runs skip the personal store entirely.

The optional [MCP helper](../Sources/attention-mcp/main.swift) translates standard input and output into requests to the running app through a [local message port](../Sources/NoteCore/CardConnection.swift). The app applies its sharing policy, checks revisions and saves edits before acknowledging a write. There is no network listener. A separate optional workspace lookup reads metadata from local manifests.

See [MCP access and limitations](MCP.md) before connecting a client and [storage and recovery](GUIDE.md#storage-and-recovery) for backup instructions.
