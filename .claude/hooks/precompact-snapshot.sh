#!/bin/bash
# PreCompact: save the working state into the handoff doc before context is summarized,
# so the next context window can pick up exactly where this one left off.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
DOC="$ROOT/HANDOFF.md"
[ -f "$DOC" ] || exit 0
trigger=$(jq -r '.trigger // "unknown"' 2>/dev/null || echo unknown)
snap=$(mktemp)
{
  echo "<!-- AUTO-SNAPSHOT:BEGIN (written by .claude/hooks/precompact-snapshot.sh — do not edit by hand) -->"
  echo "## Auto-snapshot before context refresh ($(date '+%Y-%m-%d %H:%M %Z'), trigger: $trigger)"
  echo "**Branch:** \`$(git -C "$ROOT" branch --show-current)\` · **HEAD:** \`$(git -C "$ROOT" log -1 --format='%h %s')\`"
  echo "**Unpushed commits:**"; echo '```'; git -C "$ROOT" log --oneline '@{u}..HEAD' 2>/dev/null || echo "(no upstream)"; echo '```'
  echo "**Uncommitted changes:**"; echo '```'; git -C "$ROOT" status --short | head -40; echo '```'
  echo "<!-- AUTO-SNAPSHOT:END -->"
} > "$snap"
# Replace the block between the markers (or append it if the markers are missing).
if grep -q 'AUTO-SNAPSHOT:BEGIN' "$DOC"; then
  awk -v f="$snap" '/AUTO-SNAPSHOT:BEGIN/{while((getline l < f)>0) print l; skip=1; next} /AUTO-SNAPSHOT:END/{skip=0; next} !skip' "$DOC" > "$DOC.tmp" && mv "$DOC.tmp" "$DOC"
else
  { echo; cat "$snap"; } >> "$DOC"
fi
rm -f "$snap"
echo '{"systemMessage":"Saved working state to HANDOFF.md before compacting."}'
