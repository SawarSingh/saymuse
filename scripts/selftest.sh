#!/usr/bin/env bash
# Developer end-to-end check. Focus a text field in any app first (or pass --textedit).
#   scripts/selftest.sh [--textedit] [--file audio.wav] [--say "text to speak"] [--hold seconds]
#                       [--handsfree] [--correct "heard=>corrected"]
# --handsfree double-taps instead of holding; --correct edits the field afterwards and checks
# that Saymuse learned the fix.
# --file feeds an audio file instead of the mic; --say speaks through the speakers so the real
# microphone path is exercised. Needs: Saymuse running with Microphone + Accessibility granted.
set -euo pipefail
HOLD=4; FILE=""; SAY=""; TEXTEDIT=0; MODE=hold; CORRECT=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --hold) HOLD="$2"; shift 2 ;;
    --file) FILE="$2"; shift 2 ;;
    --say) SAY="$2"; shift 2 ;;
    --textedit) TEXTEDIT=1; shift ;;
    --handsfree) MODE=handsfree; shift ;;
    --correct) CORRECT="$2"; shift 2 ;;
    *) echo "unknown option $1" >&2; exit 2 ;;
  esac
done
DOMAIN=dev.saymuse.Saymuse
RESULT="$HOME/Library/Application Support/Saymuse/selftest.json"

if [[ -n "$FILE" ]]; then defaults write $DOMAIN debugAudioFile "$(cd "$(dirname "$FILE")" && pwd)/$(basename "$FILE")"
else defaults delete $DOMAIN debugAudioFile 2>/dev/null || true; fi
if [[ "$(defaults read $DOMAIN debugHooks 2>/dev/null || echo 0)" != 1 ]]; then
  defaults write $DOMAIN debugHooks -bool YES
  pkill -x Saymuse 2>/dev/null || true; sleep 1
fi
pgrep -x Saymuse >/dev/null || { open -a Saymuse; sleep 3; }

if [[ $TEXTEDIT == 1 ]]; then
  DOC="${TMPDIR:-/tmp}/saymuse-selftest-$$.txt"; : > "$DOC"
  open -a TextEdit "$DOC"; sleep 2
fi

rm -f "$RESULT"
swift - "$HOLD|$MODE|$CORRECT" <<'SWIFT'
import Foundation
DistributedNotificationCenter.default().postNotificationName(.init("dev.saymuse.selftest"), object: CommandLine.arguments[1], userInfo: nil, deliverImmediately: true)
SWIFT
[[ -n "$SAY" ]] && { sleep 0.6; say "$SAY"; }
for _ in $(seq 1 120); do [[ -f "$RESULT" ]] && break; sleep 0.5; done
defaults delete $DOMAIN debugAudioFile 2>/dev/null || true
cat "$RESULT" 2>/dev/null || { echo "no result (is Saymuse running with permissions granted?)" >&2; exit 1; }
