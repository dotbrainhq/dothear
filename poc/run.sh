#!/bin/zsh
# Builds the proof of concept, wraps it in a small app so macOS asks for the
# microphone and system audio permissions under its own name, and shows its output.
# Usage: ./run.sh [--seconds 120] [--model v3|ultra|redux] [--vp]
set -e
cd "${0:A:h}"

swift build -c release 2>&1 | grep -E "error|Build complete" || true

app=build/hearpoc.app
mkdir -p $app/Contents/MacOS
cp .build/release/hearpoc $app/Contents/MacOS/hearpoc
cp Info.plist $app/Contents/Info.plist
# A real signing identity keeps the permissions across rebuilds. Ad-hoc signing asks again every build.
identity=$(security find-identity -v -p codesigning | awk '/Apple Development|Developer ID/ {print $2; exit}')
codesign --force --sign "${identity:--}" --identifier com.dothear.poc $app 2>/dev/null

log=build/hearpoc.log
: > $log
open -n -W --stdout $log --stderr $log $app --args "$@" &
opener=$!
trap 'pkill -INT -f "hearpoc.app/Contents/MacOS/hearpoc"' INT
tail -n +1 -f $log &
tailer=$!
wait $opener || wait $opener || true
sleep 0.5
kill $tailer 2>/dev/null
