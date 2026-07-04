#!/bin/bash
# ============================================================================
# uninstall.sh — Stops and removes the two daily schedules.
# ----------------------------------------------------------------------------
# This unloads the morning and night LaunchAgents and deletes their files from
# ~/Library/LaunchAgents/. It does NOT delete this project folder, your config,
# your messages, or your logs — only the scheduling. You can re-install any
# time by running ./install.sh again.
# ============================================================================

set -u

USERNAME="$(whoami)"
UID_NUM="$(id -u)"
LAUNCH_AGENTS_DIR="$HOME/Library/LaunchAgents"

MORNING_LABEL="com.${USERNAME}.whatsapp.morning"
NIGHT_LABEL="com.${USERNAME}.whatsapp.night"
MORNING_PLIST="$LAUNCH_AGENTS_DIR/${MORNING_LABEL}.plist"
NIGHT_PLIST="$LAUNCH_AGENTS_DIR/${NIGHT_LABEL}.plist"

echo "=============================================="
echo " WhatsApp Daily Messages — uninstaller"
echo "=============================================="

remove_agent() {
	local label="$1" plist="$2"

	# Stop it (try both modern and older commands; ignore errors).
	launchctl bootout "gui/${UID_NUM}/${label}" >/dev/null 2>&1
	launchctl unload "$plist" >/dev/null 2>&1

	if [ -f "$plist" ]; then
		rm -f "$plist"
		echo "  removed $plist"
	else
		echo "  (nothing to remove for $label)"
	fi
}

remove_agent "$MORNING_LABEL" "$MORNING_PLIST"
remove_agent "$NIGHT_LABEL" "$NIGHT_PLIST"

echo
echo "Done. The daily messages are now switched off."
echo "Re-run ./install.sh to turn them back on."
