<img src="Collect%20FV%20PSSO%20Logs%20Icon.png" alt="Collect FV PSSO Logs" width="128">

# Collect FileVault and PSSO Logs
![platform][platform-Jamf-shield] ![language][language-zshell-shield] ![ui][ui-swiftDialog-shield]

**macOS** script for use in **Jamf** that collects FileVault and Platform SSO logs and state info into a zip for troubleshooting FileVault login issues.

---

## Overview

| Script | Collects FileVault State | Collects PSSO State | Pulls Unified Logs | Shows Progress | Makes Changes |
|--------|--------------------------|---------------------|--------------------|----------------|---------------|
| [Collect FileVault PSSO Logs](./Collect%20FileVault%20PSSO%20Logs.zsh) | ✅ | ✅ | ✅ | ✅ | ❌ |

---

## Table of Contents

- [What It Does](#what-it-does)
- [Where It Looks](#where-it-looks)
- [How It Works](#how-it-works)
- [Usage](#usage)
- [Notes for Developers](#notes-for-developers)

---

## What It Does

- Captures FileVault, Secure Token, Bootstrap Token, and Platform SSO state
- Pulls the unified log for PSSO, FileVault, and login related processes
- Shows the user a swiftDialog progress window while it runs
- Zips everything to the user's Desktop, or `/Users/Shared` if no one is logged in

---

## Where It Looks

**Output zip:**
```
~/Desktop/FV_PSSO_Logs_<ComputerName>_<timestamp>.zip
```

**System-level paths:**
- `/usr/bin/fdesetup`
- `/usr/sbin/diskutil`
- `/usr/bin/profiles`
- `/usr/bin/app-sso`
- `/usr/sbin/sysadminctl`
- `/usr/bin/dscl`
- `/usr/bin/log`
- `/usr/local/bin/dialog`
- `/Users/Shared` (zip location when no one is logged in)
- `/private/tmp` (working folder, removed when done)

**User paths (logged-in user only):**
- `~/Desktop`

**Log file:**
```
~/Library/Logs/ORG/Collect FileVault and PSSO Logs <date>.log
```

---

## How It Works

1. **Find the user**
   - Uses the target user from Parameter 5, or the logged in user if it's blank
   - Skips the user checks if no one is logged in and no target user is set

2. **Open the progress window**
   - Only opens if a user is logged in and swiftDialog is installed

3. **Capture device state**
   - Saves macOS version, FileVault status and users, APFS crypto users, Bootstrap Token status, and PSSO device state to `state.txt`

4. **Capture user state**
   - Saves Secure Token status and AuthenticationAuthority for the target user
   - Saves PSSO user state only if the target user is the one logged in

5. **Pull the unified log**
   - Saves the last 24 hours (or Parameter 4) of AppSSO, extensiblesso, loginwindow, SecurityAgent, authd, fdesetup, and opendirectoryd entries to `unified.log`

6. **Zip it up**
   - Zips `state.txt`, `unified.log`, and the script log, then gives the user ownership if it's on their Desktop
   - Cleans up the working folder and lets the user know it's done

---

## Usage

Intended to be deployed as a Jamf policy:

- Must be run as root
- Run on demand for the Mac computer being troubleshot
- swiftDialog is optional, the progress window only shows if it's installed and a user is logged in

**Parameters:**

| Parameter | Variable | Description | Default |
|-----------|----------|-------------|---------|
| 4 | `log_hours` | How many hours of unified logs to collect | `24` |
| 5 | `target_user` | Username to check FileVault and PSSO state for | `Logged in user` |

---

## Notes for Developers

- The FileVault unlock happens pre-boot, so the unified log has limited info on it. `state.txt` is usually the most useful part
- 24 hours of logs can run 20+ MB, lower Parameter 4 if it's too much to dig through
- The progress bar sits still while the unified log is pulled, since `log show` doesn't report progress
- For more detail, enable AppSSO debug logging before reproducing the issue with `log config --subsystem com.apple.AppSSO --mode "level:debug,persist:debug"`, then set it back with `log config --subsystem com.apple.AppSSO --reset`

[platform-Jamf-shield]: https://img.shields.io/badge/platform-Jamf-blue
[language-zshell-shield]: https://img.shields.io/badge/language-zshell-green
[ui-swiftDialog-shield]: https://img.shields.io/badge/ui-swiftDialog-yellow
