#!/usr/bin/env bash
# Prove that `--emit-test` output compiles and runs.
#
# The generated test is pasted into a real MoonBit package (here: api/, as a
# white-box test, where `@api.verdict` is spelled `verdict`), then `moon test`
# is run. The finding is real and still unfixed, so the test is expected to
# COMPILE and then FAIL on its assertion — that failure is the proof it ran.
#
#   script/verify-emit-test.sh
#
# Exits 0 when the emitted test compiled and failed with the expected message.
set -uo pipefail
cd "$(dirname "$0")/.."

probe="api/zz_emit_probe_wbtest.mbt"
cleanup() { rm -f "$probe"; }
trap cleanup EXIT

out="$(moon run cli --target wasm-gc -- run --target varint --seed 1 --max-execs 5000 --emit-test 2>&1)"
start=$(printf '%s\n' "$out" | grep -n "Needs, in this package's moon.pkg" | head -1 | cut -d: -f1)
if [ -z "$start" ]; then
  echo "FAIL  --emit-test produced no test block"
  exit 1
fi
printf '%s\n' "$out" | tail -n +"$start" | sed 's/@api\.verdict(/verdict(/' > "$probe"

result="$(moon test --target wasm-gc -p moonsting/api 2>&1)"
code=$?
if printf '%s\n' "$result" | grep -q "the oracle still rejects this input"; then
  echo "PASS  emitted test compiled and ran; it fails on its assertion as designed"
  echo "      ($(printf '%s\n' "$result" | grep -c 'regress: varint') test line(s) matched)"
  exit 0
fi
if [ "$code" -eq 0 ]; then
  echo "FAIL  emitted test passed — the finding is supposed to be present"
  exit 1
fi
echo "FAIL  emitted test did not compile or did not run"
printf '%s\n' "$result" | tail -20
exit 1
