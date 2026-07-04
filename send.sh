#!/bin/bash
# ============================================================================
# send.sh — Sends one WhatsApp message to the configured recipient.
# ----------------------------------------------------------------------------
# Usage:
#     ./send.sh morning      # pick + send a morning message
#     ./send.sh night        # pick + send a night message
#
# What it does, step by step:
#   1. Reads your settings from config.sh.
#   2. Waits a RANDOM amount of time inside the time window (so the message
#      arrives at a natural, slightly different time each day).
#      (This random wait is skipped when SKIP_DELAY=1, used by test_send.sh.)
#   3. Picks a random message from the right pool, avoiding the one used last.
#   4. Cleans up the phone number (keeps digits only).
#   5. Sends the message headlessly via node-sender/send.js, which talks to
#      WhatsApp over the network as a linked device. No GUI, no keystrokes —
#      works while the Mac is locked and the display is asleep.
#   6. Writes what happened to logs/sent.log.
#
# This script is designed to be safe to run during setup: if the phone number
# in config.sh is still the placeholder, it does a "dry run" and sends nothing.
# ============================================================================

set -u  # treat use of unset variables as an error

# --- Figure out where this script lives, so all paths work no matter how it
# --- is launched (by you, by test_send.sh, or by launchd). ------------------
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR" || exit 1

CONFIG_FILE="$SCRIPT_DIR/config.sh"
LOG_DIR="$SCRIPT_DIR/logs"
STATE_DIR="$SCRIPT_DIR/.state"
SENT_LOG="$LOG_DIR/sent.log"

mkdir -p "$LOG_DIR" "$STATE_DIR"

# This placeholder number means "the user hasn't set a real number yet".
PLACEHOLDER_DIGITS="15551234567"

# ----------------------------------------------------------------------------
# Helper: write a timestamped line to the log AND to the screen.
# ----------------------------------------------------------------------------
log() {
	local line
	line="$(date '+%Y-%m-%d %H:%M:%S')  $*"
	echo "$line"
	echo "$line" >> "$SENT_LOG"
}

# ----------------------------------------------------------------------------
# Helper: convert an "HH:MM" string into seconds-since-midnight.
# The 10# prefix forces base-10 so values like 08 or 09 aren't read as octal.
# ----------------------------------------------------------------------------
to_seconds() {
	local hhmm="$1"
	local h="${hhmm%%:*}"
	local m="${hhmm##*:}"
	echo $(( 10#$h * 3600 + 10#$m * 60 ))
}

# ----------------------------------------------------------------------------
# Helper: a random integer in the range 0..N (inclusive). Combines two calls
# to $RANDOM so the range can comfortably exceed 32767 (e.g. wide windows).
# ----------------------------------------------------------------------------
random_up_to() {
	local max="$1"
	if [ "$max" -le 0 ]; then
		echo 0
		return
	fi
	echo $(( (RANDOM * 32768 + RANDOM) % (max + 1) ))
}

# ============================================================================
# 1. Validate the argument (morning or night)
# ============================================================================
MODE="${1:-}"
if [ "$MODE" != "morning" ] && [ "$MODE" != "night" ]; then
	log "ERROR: Missing or invalid argument. Usage: send.sh morning|night"
	exit 1
fi

# ============================================================================
# 2. Load configuration
# ============================================================================
if [ ! -f "$CONFIG_FILE" ]; then
	log "ERROR: config.sh not found at $CONFIG_FILE"
	exit 1
fi
# shellcheck source=/dev/null
source "$CONFIG_FILE"

# Pick the right window + message pool + state file for this mode.
if [ "$MODE" = "morning" ]; then
	WINDOW_START="${MORNING_WINDOW_START:-08:00}"
	WINDOW_END="${MORNING_WINDOW_END:-09:30}"
	POOL_FILE="$SCRIPT_DIR/morning_messages.txt"
	STATE_FILE="$STATE_DIR/last_morning"
else
	WINDOW_START="${NIGHT_WINDOW_START:-21:00}"
	WINDOW_END="${NIGHT_WINDOW_END:-22:00}"
	POOL_FILE="$SCRIPT_DIR/night_messages.txt"
	STATE_FILE="$STATE_DIR/last_night"
fi

# ============================================================================
# 3. Random in-window delay (so the send time varies naturally each day).
#    Skipped when SKIP_DELAY=1 (used by test_send.sh for an instant send).
# ============================================================================
if [ "${SKIP_DELAY:-0}" = "1" ]; then
	log "INFO ($MODE): SKIP_DELAY set — sending immediately (no random wait)."
else
	START_SEC="$(to_seconds "$WINDOW_START")"
	END_SEC="$(to_seconds "$WINDOW_END")"
	WINDOW_LEN=$(( END_SEC - START_SEC ))
	if [ "$WINDOW_LEN" -lt 0 ]; then
		log "WARNING ($MODE): window end ($WINDOW_END) is before start ($WINDOW_START). Using no delay."
		WINDOW_LEN=0
	fi
	DELAY="$(random_up_to "$WINDOW_LEN")"
	log "INFO ($MODE): window $WINDOW_START-$WINDOW_END. Waiting ${DELAY}s before sending for a natural send time."
	sleep "$DELAY"
fi

# ============================================================================
# 4. Pick a random message from the pool, avoiding any message used in the
#    last NO_REPEAT_DAYS sends of this mode (one send per day = ~2 weeks).
#    The state file keeps the recently used line indices, one per line,
#    oldest first.
# ============================================================================
NO_REPEAT_DAYS=14

if [ ! -f "$POOL_FILE" ]; then
	log "ERROR ($MODE): message pool not found at $POOL_FILE"
	exit 1
fi

# Read non-empty lines into an array (works on macOS' default bash 3.2).
messages=()
while IFS= read -r line || [ -n "$line" ]; do
	[ -z "$line" ] && continue
	messages+=("$line")
done < "$POOL_FILE"

COUNT="${#messages[@]}"
if [ "$COUNT" -eq 0 ]; then
	log "ERROR ($MODE): message pool $POOL_FILE is empty."
	exit 1
fi

# If the pool is small, we can't exclude 14 — leave at least one candidate.
EXCLUDE=$(( NO_REPEAT_DAYS ))
if [ "$EXCLUDE" -ge "$COUNT" ]; then
	EXCLUDE=$(( COUNT - 1 ))
fi

# The most recent EXCLUDE indices from the state file (numeric lines only).
RECENT="$(grep -E '^[0-9]+$' "$STATE_FILE" 2>/dev/null | tail -n "$EXCLUDE" || true)"

used_recently() {
	local idx="$1" r
	for r in $RECENT; do
		[ "$idx" -eq "$r" ] && return 0
	done
	return 1
}

INDEX=$(( RANDOM % COUNT ))
while used_recently "$INDEX"; do
	INDEX=$(( RANDOM % COUNT ))
done

# Append this pick and trim the state file to the last NO_REPEAT_DAYS entries.
{ printf '%s\n' "$RECENT"; echo "$INDEX"; } | grep -E '^[0-9]+$' | tail -n "$NO_REPEAT_DAYS" > "$STATE_FILE"
MESSAGE="${messages[$INDEX]}"

# ============================================================================
# 5. Normalize the phone number (keep digits only).
# ============================================================================
PHONE_DIGITS="$(printf '%s' "${RECIPIENT_PHONE:-}" | tr -cd '0-9')"

if [ -z "$PHONE_DIGITS" ]; then
	log "ERROR ($MODE): RECIPIENT_PHONE in config.sh is empty. Please set it."
	exit 1
fi


# ============================================================================
# 6. Safety guard: if the number is still the placeholder, do a DRY RUN.
#    This means the script is safe to run during setup/testing — it will not
#    message anyone until you put in a real number.
# ============================================================================
if [ "$PHONE_DIGITS" = "$PLACEHOLDER_DIGITS" ]; then
	log "DRY RUN ($MODE): RECIPIENT_PHONE is still the placeholder ($RECIPIENT_PHONE)."
	log "DRY RUN ($MODE): Nothing was sent. Would have sent: \"$MESSAGE\""
	log "DRY RUN ($MODE): Edit config.sh and set RECIPIENT_PHONE to your mum's real number."
	exit 0
fi

# ============================================================================
# 7. Send the message headlessly via the linked-device sender (node-sender).
#    This works while the Mac is locked and the display is asleep, because it
#    talks to WhatsApp over the network as a linked device — it does NOT drive
#    the WhatsApp desktop app, so no Accessibility/Automation/keystrokes needed.
# ============================================================================
# launchd runs with a minimal PATH that excludes Homebrew, so resolve node's
# absolute path from the usual locations (and fall back to PATH if present).
NODE_BIN=""
for cand in /opt/homebrew/bin/node /usr/local/bin/node "$(command -v node 2>/dev/null || true)"; do
	if [ -n "$cand" ] && [ -x "$cand" ]; then
		NODE_BIN="$cand"
		break
	fi
done
if [ -z "$NODE_BIN" ]; then
	log "ERROR ($MODE): node executable not found. Install Node.js or set its path in send.sh."
	exit 1
fi

SENDER_JS="$SCRIPT_DIR/node-sender/send.js"
if [ ! -f "$SENDER_JS" ]; then
	log "ERROR ($MODE): headless sender not found at $SENDER_JS"
	exit 1
fi

log "INFO ($MODE): sending to +$PHONE_DIGITS via WhatsApp (linked device) ..."
RESULT="$("$NODE_BIN" "$SENDER_JS" "$PHONE_DIGITS" "$MESSAGE" 2>&1)"
SEND_STATUS=$?

if [ "$SEND_STATUS" -ne 0 ]; then
	log "ERROR ($MODE): $RESULT"
	log "HINT: If it says 'not logged in' / 'logged out', run:  cd node-sender && npm run login"
	exit 1
fi

log "SENT ($MODE): \"$MESSAGE\"  ->  +$PHONE_DIGITS"
exit 0
