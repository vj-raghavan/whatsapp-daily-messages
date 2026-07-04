#!/bin/bash
# ============================================================================
# install.sh — Sets up the two daily schedules (morning + night).
# ----------------------------------------------------------------------------
# This reads your time windows from config.sh, fills in the LaunchAgent
# templates with the correct paths and your username, installs them into
# ~/Library/LaunchAgents/, and tells macOS to start running them.
#
# It is safe to run more than once — it always removes any previous version
# of these schedules first, so you can re-run it after changing your times.
# ============================================================================

set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR" || exit 1

CONFIG_FILE="$SCRIPT_DIR/config.sh"
SEND_SCRIPT="$SCRIPT_DIR/send.sh"
LOG_DIR="$SCRIPT_DIR/logs"
TEMPLATE_DIR="$SCRIPT_DIR/launchagents"
LAUNCH_AGENTS_DIR="$HOME/Library/LaunchAgents"

USERNAME="$(whoami)"
UID_NUM="$(id -u)"
MORNING_LABEL="com.${USERNAME}.whatsapp.morning"
NIGHT_LABEL="com.${USERNAME}.whatsapp.night"

echo "=============================================="
echo " WhatsApp Daily Messages — installer"
echo "=============================================="

# --- Sanity checks ----------------------------------------------------------
if [ ! -f "$CONFIG_FILE" ]; then
	echo "ERROR: config.sh not found. Are you running this from the project folder?"
	exit 1
fi
if [ ! -f "$SEND_SCRIPT" ]; then
	echo "ERROR: send.sh not found next to install.sh."
	exit 1
fi

mkdir -p "$LOG_DIR" "$LAUNCH_AGENTS_DIR"

# --- Load config to read the window start times -----------------------------
# shellcheck source=/dev/null
source "$CONFIG_FILE"

MORNING_START="${MORNING_WINDOW_START:-08:00}"
NIGHT_START="${NIGHT_WINDOW_START:-21:00}"

# Split "HH:MM" into hour and minute, forcing base-10 (so 08/09 aren't octal).
MORNING_HOUR=$(( 10#${MORNING_START%%:*} ))
MORNING_MIN=$(( 10#${MORNING_START##*:} ))
NIGHT_HOUR=$(( 10#${NIGHT_START%%:*} ))
NIGHT_MIN=$(( 10#${NIGHT_START##*:} ))

# ----------------------------------------------------------------------------
# Helper: build one plist from its template by substituting the __TOKENS__.
# Args: <template_path> <label> <mode> <hour> <minute> <output_path>
# ----------------------------------------------------------------------------
build_plist() {
	local template="$1" label="$2" mode="$3" hour="$4" minute="$5" out="$6"
	local stdout_path="$LOG_DIR/${mode}.out.log"
	local stderr_path="$LOG_DIR/${mode}.err.log"

	sed \
		-e "s|__LABEL__|${label}|g" \
		-e "s|__SCRIPT_PATH__|${SEND_SCRIPT}|g" \
		-e "s|__WORKDIR__|${SCRIPT_DIR}|g" \
		-e "s|__HOUR__|${hour}|g" \
		-e "s|__MINUTE__|${minute}|g" \
		-e "s|__STDOUT__|${stdout_path}|g" \
		-e "s|__STDERR__|${stderr_path}|g" \
		"$template" > "$out"
}

# ----------------------------------------------------------------------------
# Helper: (re)load a LaunchAgent. Removes any existing copy first so this is
# idempotent. Uses the modern `bootstrap` command, falling back to `load -w`.
# Args: <label> <plist_path>
# ----------------------------------------------------------------------------
load_agent() {
	local label="$1" plist="$2"

	# Remove any previously-loaded version (ignore errors if not loaded).
	launchctl bootout "gui/${UID_NUM}/${label}" >/dev/null 2>&1
	launchctl unload "$plist" >/dev/null 2>&1

	# Try the modern command first.
	if launchctl bootstrap "gui/${UID_NUM}" "$plist" 2>/dev/null; then
		echo "  loaded $label (via bootstrap)"
		return 0
	fi

	# Fall back to the older, still-supported command.
	if launchctl load -w "$plist" 2>/dev/null; then
		echo "  loaded $label (via load -w)"
		return 0
	fi

	echo "  WARNING: could not load $label. You may need to grant permissions"
	echo "           and re-run, or load it manually with:"
	echo "             launchctl bootstrap gui/${UID_NUM} \"$plist\""
	return 1
}

# --- Build + install the two agents -----------------------------------------
MORNING_PLIST="$LAUNCH_AGENTS_DIR/${MORNING_LABEL}.plist"
NIGHT_PLIST="$LAUNCH_AGENTS_DIR/${NIGHT_LABEL}.plist"

echo
echo "Building schedules..."
echo "  Morning: fires daily at ${MORNING_START} (then random wait within the window)"
echo "  Night:   fires daily at ${NIGHT_START} (then random wait within the window)"

build_plist "$TEMPLATE_DIR/com.user.whatsapp.morning.plist.template" \
	"$MORNING_LABEL" "morning" "$MORNING_HOUR" "$MORNING_MIN" "$MORNING_PLIST"

build_plist "$TEMPLATE_DIR/com.user.whatsapp.night.plist.template" \
	"$NIGHT_LABEL" "night" "$NIGHT_HOUR" "$NIGHT_MIN" "$NIGHT_PLIST"

echo
echo "Installing into $LAUNCH_AGENTS_DIR ..."
load_agent "$MORNING_LABEL" "$MORNING_PLIST"
load_agent "$NIGHT_LABEL" "$NIGHT_PLIST"

echo
echo "=============================================="
echo " Done!"
echo "=============================================="
echo "Installed schedules:"
echo "  $MORNING_PLIST"
echo "  $NIGHT_PLIST"
echo
echo "Check they are loaded with:"
echo "  launchctl list | grep whatsapp"
echo
echo "IMPORTANT NEXT STEPS (if you haven't already):"
echo "  1. Make sure RECIPIENT_PHONE in config.sh is your mum's real number."
echo "  2. Pair the sender with your WhatsApp once:  cd node-sender && npm run login"
echo "  3. Run ./test_send.sh morning  to confirm a message actually sends."
echo
echo "Messages are sent every day. Send times vary naturally within each window."
