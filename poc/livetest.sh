#!/bin/zsh
# Self test: starts the app, speaks two lines through the speakers, prints the log.
cd "${0:A:h}"
(./run.sh --seconds 34 "$@" > /dev/null 2>&1 &)
sleep 1
i=0; until pgrep -f "hearpoc.app/Contents/MacOS" >/dev/null && grep -qE "Ctrl\+C|failed|rror" build/hearpoc.log; do sleep 1; ((i++ > 90)) && break; done
sleep 1
say "This is the other side of the call speaking. Can you hear the system audio clearly?"
sleep 2
say "Second sentence from the remote speaker, about the project deadline next week."
i=0; until grep -q Summary build/hearpoc.log; do sleep 1; ((i++ > 60)) && break; done
sleep 1; cat build/hearpoc.log
