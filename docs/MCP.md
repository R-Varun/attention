# Attention and MCP

The Model Context Protocol (MCP) lets a client such as Codex work with the notes you choose. It’s off by default. A card in the protocol is just a sticky note. A note can cover one small reminder or a whole effort across projects.

| A sticky might say | What goes inside |
|---|---|
| Would annual billing help? | A few sentences and no steps. |
| Decide whether to launch | Compare both flows, ask support, write down the decision. |
| Fix sign-in on mobile | Reproduce, change the app and server, verify on a phone. Two PRs can belong here. |
| Review the draft | Leave the next question, wait for the reply, then resolve with an outcome. |

## Try one note with Codex

1. [Build Attention](../README.md#build-on-your-mac), put the app in Applications, then open it. Choose **Attention → MCP access → Selected notes**.
2. Create a note with a harmless example, such as “Try the new checkout on a phone”. Choose **… → Share with MCP…**, then **… → Make current**.
3. With the Codex CLI installed, run the following command from the repository root.

```sh
scripts/setup-codex.sh --read-only
```

Start a fresh Codex session and ask “What’s on my current Attention note?” The read-only helper can look up shared notes. If you want the client to make edits too, run `scripts/setup-codex.sh` without the flag and start a fresh session.

To add an optional workspace lookup, pass `--workspace /absolute/path/to/workspace` to either command. See [what that exposes](#workspace-and-privacy) first.

Rerun to replace this server’s settings. An optional `--owner example` registers `attention-example` instead. Verify with `codex mcp get attention --json` and start a fresh session. Remove the default entry with `codex mcp remove attention`. See [Codex MCP configuration](https://developers.openai.com/codex/mcp/).

For other clients, register the following [stdio](https://modelcontextprotocol.io/specification/2025-11-25/basic/transports) command and arguments. Remove `--read-only` to allow edits.

```text
/Applications/Attention.app/Contents/MacOS/attention-mcp serve --owner personal --read-only
```

## Choose access once

Every note is an effort. It gets a stable ID from the existing note UUID or an explicit workspace ID. Renaming a note or checking off steps preserves its ID.

- **Off** closes the card connection.
- **Selected notes** includes notes you share from **… → Share with MCP…** and client-created notes. Previous workspace links retain access.
- **All personal notes** includes existing and future personal notes, including resolved and archived notes. **… → Make private** hides an individual note from MCP. The library offers the same control for a closed note. Your Mac remembers these choices in app preferences. Recheck them if you reset preferences or move to another Mac.

Use **Make current** on any open note. A private current note stays local. Wait, Resolve and Archive clear current. When a note returns from waiting it leaves your newer focus alone. To link a visible note to a workspace, use **… → Workspace → Link to workspace…** and enter a stable key like `personal/app/launch`. Changing that key changes which owner can see the note. A separate owner connection can access only notes linked to its own scope.

## Tools

| Tool | Behavior |
|---|---|
| `attention_list` | Use `currentOnly: true` for a handoff. Search by `query` or fetch an exact `id`. A broad search returns up to 24 open and waiting cards. Narrow the query when `more` is true. |
| `attention_find` | With a workspace, supply a topic, ID or repository to get up to 25 matching identities, titles, states and same-owner repository names. |
| `attention_update` | Supply `id` and `revision`. Use `new` for a new shared card. Supplied title and detail replace those fields. `steps` appends strings. `check` and `uncheck` take existing step UUIDs. |
| `attention_focus` | Supply `previous` from the last read, target `id` and its revision. Empty `id` clears current. |
| `attention_wait` | Supply `id`, `revision`, `reason` and `minutes` until return. |
| `attention_resume` | Bring back a waiting card using `id` and `revision`. |
| `attention_resolve` | Close the whole card with `id`, `revision` and an optional `outcome`. |

After a conflict or timeout, read the card again before retrying. Preserve the user’s wording. Check a step only after verification. A finished PR usually closes one step. A person decides when the whole effort is done.

## Workspace and privacy

The optional lookup reads `<owner>/_efforts/*/effort.json` and initiative manifests in the owner’s product roots registered in `_standards/roots.json`. It skips symlinks, malformed identities and other owners. It reads names and identifiers without importing files or changing the workspace. See the [lookup implementation](../Sources/NoteCore/Scaffold.swift) for the supported layout. This lookup can run with Attention closed. Remove `--workspace` to turn it off.

The app provides card access while running with local MCP enabled. A client can create a shared card and read or change shared content including steps, blockers, outcomes and return times. Private notes, placements, timers and past completion snapshots stay out of MCP responses. A client can retain output or include it in a model request. Share only content suitable for that client. Revocation stops future access and cannot recall data already returned.

The app and adapter trust the signed-in Mac account. The owner and read-only flags constrain that adapter. They do not isolate untrusted programs running as the same Mac user, who can also read the local JSON file. Use a trusted workspace and trusted local clients.

To print only the current shared card for a script, run the following command.

```sh
/Applications/Attention.app/Contents/MacOS/attention-mcp now --owner personal --read-only
```

If no card is current the result has an empty `current` and `cards` list. A closed or disconnected app returns an error. Reopen it and check **MCP access**. Run `python3 scripts/test-mcp.py` after building to exercise the protocol against a temporary sample session.
