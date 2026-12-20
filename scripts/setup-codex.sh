#!/bin/bash
set -euo pipefail
# Only register the client. The app's Allow local MCP switch remains under user control.
helper="/Applications/Attention.app/Contents/MacOS/attention-mcp"
if [[ ! -x "$helper" ]]; then
    echo "Install the new Attention.app in Applications first." >&2
    exit 1
fi
owner=personal
server=attention
args=()
while (($#)); do
    case "$1" in
        --workspace)
            [[ $# -ge 2 && "$2" = /* && -d "$2" ]] || { echo "Supply an absolute workspace directory." >&2; exit 1; }
            args+=(--workspace "$2")
            shift 2 ;;
        --owner)
            [[ $# -ge 2 && "$2" =~ ^[a-z0-9][a-z0-9_-]{0,63}$ ]] || { echo "Invalid owner." >&2; exit 1; }
            owner="$2"
            shift 2 ;;
        --read-only) args+=(--read-only); shift ;;
        *) echo "Usage: scripts/setup-codex.sh [--workspace /path] [--owner personal] [--read-only]" >&2; exit 1 ;;
    esac
done
if [[ "$owner" != personal ]]; then server="attention-$owner"; fi
codex mcp add "$server" -- "$helper" serve --owner "$owner" ${args[@]+"${args[@]}"}
echo "In Attention, choose MCP access and a note scope. Open a fresh Codex session to see the tools."
