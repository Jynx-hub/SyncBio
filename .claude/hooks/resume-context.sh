#!/bin/bash
# SessionStart (compact|resume): re-inject the handoff doc + approved plan after a context refresh.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
DOC="$ROOT/HANDOFF.md"
PLAN="$HOME/.claude/plans/delegated-doodling-scroll.md"
[ -f "$DOC" ] || exit 0
ctx="CONTEXT WAS REFRESHED. Resume the BreathTalk demo polish task from this handoff and plan. Do not re-ask decisions listed there; continue with 'Next up'. Keep updating the handoff doc as each step finishes.

===== HANDOFF: HANDOFF.md =====
$(cat "$DOC")"
[ -f "$PLAN" ] && ctx="$ctx

===== APPROVED PLAN: $PLAN =====
$(cat "$PLAN")"
jq -n --arg c "$ctx" '{hookSpecificOutput:{hookEventName:"SessionStart",additionalContext:$c}}'
