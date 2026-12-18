#!/bin/zsh --no-rcs

####################################################################################################
#
# Collect FileVault and PSSO Logs
#
####################################################################################################
#
# Description
#
#   Collects unified logs and current state info for FileVault and Platform SSO, then zips
#   everything to the user's Desktop (or /Users/Shared if no one is logged in) so it can be
#   pulled off the computer for troubleshooting FileVault login issues.
#
####################################################################################################
#
# HISTORY
#
#   Version 1.0.0, 12.17.2026, Mike Fredette (@beatlemike)
#
####################################################################################################

####################################################################################################
#
# Global Variables
#
####################################################################################################

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Jamf Parameters
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

log_hours="${4:-"24"}"          # Parameter 4: How many hours of logs to collect (eg: 24)
target_user="${5:-""}"          # Parameter 5: Username to check (blank = logged in user)

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Variable Types
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Computer name (ORG naming is S + asset tag) and timestamp for the zip name
computer_name=$(/usr/sbin/scutil --get ComputerName)
timestamp=$(/bin/date "+%Y-%m-%d_%H.%M.%S")

# Working folder, output files, and final zip location
work_dir="/private/tmp/FV_PSSO_Logs_${computer_name}_${timestamp}"
state_file="$work_dir/state.txt"
unified_file="$work_dir/unified.log"
zip_name="FV_PSSO_Logs_${computer_name}_${timestamp}.zip"

# swiftDialog binary, command file, and total progress steps
dialog_binary="/usr/local/bin/dialog"
dialog_command_file="/var/tmp/dialog_fv_psso.log"
dialog_steps=11
show_dialog=false

# Unified log predicate for PSSO, FileVault, and login related processes
log_predicate='subsystem == "com.apple.AppSSO" OR subsystem == "com.apple.extensiblesso" OR process == "AppSSOAgent" OR process == "AppSSODaemon" OR process == "loginwindow" OR process == "SecurityAgent" OR process == "authd" OR process == "fdesetup" OR subsystem == "com.apple.opendirectoryd"'

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# User
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Get the logged in user and their home folder
logged_in_user=$(/usr/bin/stat -f %Su /dev/console)
user_home=$(/usr/bin/dscl . -read "/Users/$logged_in_user" NFSHomeDirectory | /usr/bin/awk '{print $2}')

# Save the zip to the user's Desktop if someone's logged in, otherwise /Users/Shared
if [[ -z "$logged_in_user" || "$logged_in_user" == "root" || "$logged_in_user" == "loginwindow" ]]; then
	zip_path="/Users/Shared/$zip_name"
else
	zip_path="$user_home/Desktop/$zip_name"
fi

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Logging
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Use the user's Logs folder if someone's logged in, otherwise the system Logs folder
if [[ -z "$logged_in_user" || "$logged_in_user" == "root" || "$logged_in_user" == "loginwindow" ]]; then
	log_dir="/Library/Logs/ORG"
else
	log_dir="$user_home/Library/Logs/ORG"
fi
log_name="Collect FileVault and PSSO Logs $(/bin/date "+%Y-%m-%d %H.%M.%S").log"
logfile="$log_dir/$log_name"

####################################################################################################
#
# Functions
#
####################################################################################################

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Logging
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Logs a timestamped message to terminal
logMe() {
	local msg="$1"
	local notimestamp="$2"

	if [[ -z "$msg" || -n "$notimestamp" ]]; then
		echo "$msg"
		[[ -n "$logfile" ]] && echo "$msg" >> "$logfile"
		return
	fi

	local ts
	ts=$(date "+%b %e %T")

	echo "$ts $msg"
	[[ -n "$logfile" ]] && echo "$ts $msg" >> "$logfile"
}

# Logs a success message
logSuccess() {
	logMe "✅ $1"
}

# Logs a warning message
logWarn() {
	logMe "⚠️ $1"
}

# Logs an error message
logError() {
	logMe "❌ $1"
}

# Logs the closing banner and exits with the given code
exitScript() {
	logMe ""
	logMe "================================================================" "banner"
	if [[ "$1" -eq 0 ]]; then
		logMe " ✅ Collect FileVault and PSSO Logs Complete" "banner"
	else
		logMe " ❌ Collect FileVault and PSSO Logs Failed ($1)" "banner"
	fi
	logMe "================================================================" "banner"

	exit "$1"
}

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# swiftDialog
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Opens the progress window (only if a user is logged in and swiftDialog is installed)
startDialog() {
	if [[ -z "$logged_in_user" || "$logged_in_user" == "root" || "$logged_in_user" == "loginwindow" ]]; then
		logWarn "No user logged in, skipping progress window"
		return
	fi

	if [[ ! -x "$dialog_binary" ]]; then
		logWarn "swiftDialog not installed, skipping progress window"
		return
	fi

	# Start with a fresh command file
	/bin/rm -f "$dialog_command_file"
	/usr/bin/touch "$dialog_command_file"
	/bin/chmod 644 "$dialog_command_file"

	"$dialog_binary" \
		--title "Collecting Logs" \
		--message "IT is collecting some logs to help troubleshoot your login. This only takes a minute, you can keep working." \
		--icon "SF=lock.shield" \
		--progress "$dialog_steps" \
		--progresstext "Starting..." \
		--button1text "Done" \
		--button1disabled \
		--moveable \
		--ontop \
		--width 500 \
		--height 260 \
		--commandfile "$dialog_command_file" &

	show_dialog=true
	sleep 1
	logSuccess "Progress window opened"
}

# Sends a command to the progress window (does nothing if it isn't open)
updateDialog() {
	[[ "$show_dialog" == true ]] || return
	echo "$1" >> "$dialog_command_file"
	sleep 0.2
}

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Capture
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Runs a command and appends its output to the state file under a header
captureCmd() {
	local label="$1"
	shift

	updateDialog "progresstext: Checking $label..."

	echo "===== $label =====" >> "$state_file"
	"$@" >> "$state_file" 2>&1
	echo "" >> "$state_file"

	updateDialog "progress: increment"
	logSuccess "Captured: $label"
}

####################################################################################################
#
# Do The Thing
#
####################################################################################################

/bin/mkdir -p "$log_dir"
[[ "$log_dir" == "$user_home"* ]] && /usr/sbin/chown -R "$logged_in_user" "$log_dir"
logMe ""

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Begin Log
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

logMe "================================================================" "banner"
logMe " Collect FileVault and PSSO Logs" "banner"
logMe "================================================================" "banner"
logMe ""

# Use the logged in user if no target user was passed in
if [[ -z "$target_user" ]]; then
	if [[ -z "$logged_in_user" || "$logged_in_user" == "root" || "$logged_in_user" == "loginwindow" ]]; then
		logWarn "No user logged in and no target user set, skipping user checks"
	else
		target_user="$logged_in_user"
	fi
fi

logSuccess "Computer: $computer_name"
logSuccess "Logged in user: $logged_in_user"
logSuccess "Target user: ${target_user:-"None"}"
logSuccess "Log window: last ${log_hours}h"
logMe ""

# Make the working folder
/bin/mkdir -p "$work_dir"

# Open the progress window
startDialog
logMe ""

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Device State
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

logMe "----------------------------------------------------------------" "banner"
logMe " Device State" "banner"
logMe "----------------------------------------------------------------" "banner"
logMe ""

captureCmd "macOS Version" /usr/bin/sw_vers
captureCmd "FileVault Status" /usr/bin/fdesetup status
captureCmd "FileVault Enabled Users" /usr/bin/fdesetup list -extended
captureCmd "APFS Crypto Users" /usr/sbin/diskutil apfs listCryptoUsers /
captureCmd "Bootstrap Token Status" /usr/bin/profiles status -type bootstraptoken
captureCmd "PSSO Device State (root)" /usr/bin/app-sso platform -s

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# User State
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

logMe ""
logMe "----------------------------------------------------------------" "banner"
logMe " User State" "banner"
logMe "----------------------------------------------------------------" "banner"
logMe ""

if [[ -n "$target_user" ]]; then
	captureCmd "Secure Token Status ($target_user)" /usr/sbin/sysadminctl -secureTokenStatus "$target_user"
	captureCmd "AuthenticationAuthority ($target_user)" /usr/bin/dscl . -read "/Users/$target_user" AuthenticationAuthority

	# PSSO user state only works when that user is logged in
	if [[ "$target_user" == "$logged_in_user" ]]; then
		user_uid=$(/usr/bin/id -u "$logged_in_user")
		captureCmd "PSSO User State ($target_user)" /bin/launchctl asuser "$user_uid" /usr/bin/sudo -u "$logged_in_user" /usr/bin/app-sso platform -s
	else
		logWarn "$target_user not logged in, skipping PSSO user state"
	fi
else
	logWarn "No target user, skipping user state"
fi

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Unified Logs
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

logMe ""
logMe "----------------------------------------------------------------" "banner"
logMe " Unified Logs" "banner"
logMe "----------------------------------------------------------------" "banner"
logMe ""

# Jump to the log step (user checks may have been skipped)
updateDialog "progress: 9"
updateDialog "progresstext: Pulling system logs, this can take a minute..."

logMe "Pulling last ${log_hours}h of logs (this can take a minute)..."
/usr/bin/log show --last "${log_hours}h" --style syslog --info --debug --predicate "$log_predicate" > "$unified_file" 2>&1

if [[ -s "$unified_file" ]]; then
	logSuccess "Unified logs saved ($(/usr/bin/du -h "$unified_file" | /usr/bin/awk '{print $1}'))"
else
	logWarn "Unified log file is empty"
fi

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Zip It Up
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

logMe ""
logMe "----------------------------------------------------------------" "banner"
logMe " Zip It Up" "banner"
logMe "----------------------------------------------------------------" "banner"
logMe ""

updateDialog "progress: 10"
updateDialog "progresstext: Zipping everything up..."

# Copy this script's log into the bundle too
/bin/cp "$logfile" "$work_dir/" 2>/dev/null

if /usr/bin/ditto -c -k --keepParent "$work_dir" "$zip_path"; then
	/bin/chmod 644 "$zip_path"

	# Give the user ownership if it landed on their Desktop
	[[ "$zip_path" == "$user_home"* ]] && /usr/sbin/chown "$logged_in_user" "$zip_path"

	logSuccess "Zip saved: $zip_path"
else
	updateDialog "quit:"
	logError "Failed to create zip" && exitScript 1
fi

# Clean up the working folder
/bin/rm -rf "$work_dir"
logSuccess "Cleaned up working folder"

# Let the user know it's done and enable the Done button
updateDialog "progress: $dialog_steps"
updateDialog "progresstext: All done!"
updateDialog "message: All done! The logs were saved to your Desktop as **$zip_name**. Please send that file to IT."
updateDialog "button1: enable"

####################################################################################################
#
# Exit
#
####################################################################################################

exitScript 0
