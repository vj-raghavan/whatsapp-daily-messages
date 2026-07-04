# ============================================================================
# config.example.sh — Template for config.sh
# ============================================================================
# Copy this file to config.sh and fill in your real values:
#
#   cp config.example.sh config.sh
#
# config.sh is intentionally gitignored (it contains a real phone number),
# so this template is what's tracked in the repo instead.
# ============================================================================


# ----------------------------------------------------------------------------
# 1. WHO TO MESSAGE  (the only value you MUST change)
# ----------------------------------------------------------------------------
# Put the recipient's WhatsApp phone number here, in full international format.
#
# You can type it naturally with the +, spaces, or dashes — the script
# automatically strips everything except the digits before using it.
#
#   Examples of acceptable formats (all equivalent):
#       "+61 412 345 678"
#       "+61412345678"
#       "61412345678"
#
# IMPORTANT: include the country code (e.g. 61 for Australia, 1 for the
# USA/Canada, 44 for the UK). Do NOT include a leading 0 from the local
# number — that 0 is replaced by the country code.
#
# The value below is a PLACEHOLDER. Replace it with the real number.
RECIPIENT_PHONE="+15551234567"


# ----------------------------------------------------------------------------
# 2. MORNING TIME WINDOW
# ----------------------------------------------------------------------------
# The morning message is sent at a random moment between these two times,
# so it feels natural and not robotic. Times are 24-hour "HH:MM" format.
MORNING_WINDOW_START="08:00"
MORNING_WINDOW_END="09:30"


# ----------------------------------------------------------------------------
# 3. NIGHT TIME WINDOW
# ----------------------------------------------------------------------------
# The night message is sent at a random moment between these two times.
NIGHT_WINDOW_START="21:00"
NIGHT_WINDOW_END="22:00"
