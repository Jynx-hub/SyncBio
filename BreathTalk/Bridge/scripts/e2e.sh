#!/bin/bash
# End-to-end runs of the Bridge app on headless iOS simulators with a simulated band (FakeBand.swift) and the live
# reply server on this Mac. Each run is one patient session: Bridge checklist → Calibrate → Game cross-off to a target
# word → Conversation: a typed question, AI reply cards, breathe a target reply.
#
#   scripts/e2e.sh [runs=50] [parallel=2] [out=<dir>]
#
# COSTS MONEY: the reply server calls OpenAI (gpt-5.4-mini replies + embeddings) on every Conversation stage. Get the
# owner's OK before each batch. Set E2E_SKIP_SERVER=1 to use a server you started yourself on $E2E_PORT (e.g. one
# without --live-ai: rule cards only, free). E2E_PORT defaults to 8775, clear of a `breathtalk live` server on 8765.
set -uo pipefail
cd "$(dirname "$0")/.."
RUNS=${1:-50}; PAR=${2:-2}
OUT=${3:-$(pwd)/e2e-results/$(date +%Y%m%d-%H%M%S)}
DD=${E2E_DERIVED:-$OUT/dd}
mkdir -p "$OUT/logs"
REPO=$(cd ../.. && pwd)
PORT=${E2E_PORT:-8775}

questions=("Would you like water or juice?" "How are you feeling today?" "Do you want the lights off?" \
  "Are you in any pain?" "Should I call your daughter?" "Do you want to sit up?" "Tea or coffee?" \
  "What do you need right now?" "Is the room too cold?" "Do you want to watch TV or rest?")
# The cross-off board's first page (CrossOffOptions.fallback). Water is the all-hold code: sitting still says it.
targets=("Yes" "No" "Help" "Water")
noises=(0.5 1.0 1.0 1.5)

# 1. Simulators: clones of one iPhone 17, booted headless (simctl never opens Simulator.app).
sims=()
for i in $(seq 1 "$PAR"); do
  name="BT-E2E-$i"
  udid=$(xcrun simctl list devices | grep "$name (" | grep -oE '[0-9A-F-]{36}' | head -1)
  [ -z "$udid" ] && udid=$(xcrun simctl create "$name" "iPhone 17" 2>/dev/null | tail -1)
  xcrun simctl boot "$udid" 2>/dev/null; xcrun simctl bootstatus "$udid" -b >/dev/null
  sims+=("$udid")
done
echo "simulators: ${sims[*]}"

# 2. Build once for testing.
xcodebuild -project BreathTalkBridge.xcodeproj -scheme BreathTalkBridge -destination "platform=iOS Simulator,id=${sims[0]}" \
  -derivedDataPath "$DD" CODE_SIGNING_ALLOWED=NO build-for-testing > "$OUT/build.log" 2>&1 || { echo "build failed: $OUT/build.log"; exit 1; }
echo "built"

# 3. Reply server (live AI, gpt-5.4-mini), logging to $OUT.
if [ -z "${E2E_SKIP_SERVER:-}" ]; then
  ( cd "$REPO/breathcode" && BREATHTALK_REPLY_MODEL=gpt-5.4-mini exec python3 breath_language_server.py --live-ai \
      --port "$PORT" --log "$OUT/conversation-log.json" ) > "$OUT/server.log" 2>&1 &
  SERVER=$!; trap 'kill $SERVER 2>/dev/null' EXIT
  for _ in $(seq 1 30); do curl -sf -o /dev/null http://127.0.0.1:$PORT/conversation && break; sleep 1; done
  curl -sf -o /dev/null http://127.0.0.1:$PORT/conversation || { echo "reply server didn't start: $OUT/server.log"; exit 1; }
  echo "reply server up"
fi

# 4. Runs, PAR at a time (one per simulator).
echo -e "run\tseed\tnoise\ttarget\treply\tquestion\tresult\tseconds\tdetail" > "$OUT/results.tsv"
run_one() {
  local n=$1 udid=$2
  local seed=$n noise=${noises[$((n % 4))]} target=${targets[$((n % 4))]} reply=$(((n / 4) % 4)) q=${questions[$((n % 10))]}
  local log="$OUT/logs/run-$n.log" t0=$(date +%s)
  TEST_RUNNER_E2E_SEED=$seed TEST_RUNNER_E2E_NOISE=$noise TEST_RUNNER_E2E_GAME_TARGET="$target" \
  TEST_RUNNER_E2E_REPLY_INDEX=$reply TEST_RUNNER_E2E_QUESTION="$q" TEST_RUNNER_E2E_SERVER=127.0.0.1:$PORT \
  xcodebuild -project BreathTalkBridge.xcodeproj -scheme BreathTalkBridge -destination "platform=iOS Simulator,id=$udid" \
    -derivedDataPath "$DD" -resultBundlePath "$OUT/logs/run-$n.xcresult" test-without-building \
    -only-testing:BridgeUITests/BridgeFlowUITests/testPatientSession > "$log" 2>&1
  local code=$? secs=$(( $(date +%s) - t0 ))
  local result=PASS; [ $code -ne 0 ] && result=FAIL
  local detail; detail=$(grep -E "E2E\| |error: " "$log" | sed 's/.*E2E| //' | tr '\n' ';' | tr '\t' ' ' | cut -c1-600)
  echo -e "$n\t$seed\t$noise\t$target\t$reply\t$q\t$result\t$secs\t$detail" >> "$OUT/results.tsv"
  echo "run $n: $result (${secs}s)"
}
n=1
while [ $n -le "$RUNS" ]; do
  for udid in "${sims[@]}"; do
    [ $n -le "$RUNS" ] || break
    run_one $n "$udid" & n=$((n + 1))
  done
  wait
done
pass=$(grep -c $'\tPASS\t' "$OUT/results.tsv"); echo "DONE $pass/$RUNS passed → $OUT/results.tsv"
