#!/bin/bash
# ============================================================================
# test_send.sh — Sends ONE message right now, with no random waiting.
# ----------------------------------------------------------------------------
# Use this to check everything works end-to-end before trusting the schedule.
#
# Usage:
#     ./test_send.sh morning
#     ./test_send.sh night
#
# If you haven't set a real phone number in config.sh yet, this safely does a
# "dry run" and sends nothing — it just shows you which message it WOULD send.
# Once you set the real number, running this will send a real message
# immediately, so use it when you're ready to actually test for real.
# ============================================================================

set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

MODE="${1:-}"
if [ "$MODE" != "morning" ] && [ "$MODE" != "night" ]; then
	echo "Usage: ./test_send.sh morning|night"
	echo "  e.g. ./test_send.sh morning"
	exit 1
fi

echo "Running an immediate test send for: $MODE"
echo "(No random delay. Watch your screen — WhatsApp will pop to the front.)"
echo

# SKIP_DELAY=1 tells send.sh to skip the random in-window wait.
SKIP_DELAY=1 "$SCRIPT_DIR/send.sh" "$MODE"
STATUS=$?

echo
if [ "$STATUS" -eq 0 ]; then
	echo "Test finished. Check WhatsApp to see if the message was sent,"
	echo "and look at logs/sent.log for details."
else
	echo "Test reported a problem (exit code $STATUS). Check logs/sent.log"
	echo "and the troubleshooting section in README.md."
fi
exit "$STATUS"
