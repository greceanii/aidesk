# Installing AIDesk

AIDesk is a Mac app for running Claude Code, Codex and shells side by side, one session per terminal tab. It is a beta. It needs an Apple silicon Mac (M1 or later) with macOS 15 or later. It does not include Claude Code or Codex: install and sign in to those as usual.

## Install

1. Download `AIDesk-<version>-<build>.dmg` from [Releases](https://github.com/greceanii/aidesk/releases/latest), open it and drag AIDesk to Applications.
2. Double-click AIDesk. macOS asks once whether to open an app downloaded from the internet: choose **Open**. The build is signed by BR TEAM PRO SRL and notarized by Apple.

To check the file you received, compare `shasum -a 256 AIDesk-<version>-<build>.dmg` with the value in the release.

## What it can reach

AIDesk has no App Sandbox: like Terminal, it and what you run in it can reach what your user can. macOS may ask for access to folders such as Documents the first time a session uses them, and answers belong to the app. Programs run in it may not get the camera or microphone.

Agents get AIDesk's hooks only for sessions it starts, and only after you turn them on in Settings. It does not change the global settings of Claude Code or Codex, has no account, and sends nothing of its own to any server. Your CLIs talk to their own services as they do anywhere.

Your data stays on this Mac, in `~/Library/Application Support/dev.aidesk.AIDesk`. Terminal recordings there can hold whatever a program printed, secrets included. Settings → Terminal history limits how long they are kept. Do not send that folder to anyone.

## Update

There is no automatic update.

1. Finish or stop your sessions and quit AIDesk: quitting ends the programs still running in it.
2. Copy the data, in case you need to go back: `ditto ~/Library/Application\ Support/dev.aidesk.AIDesk ~/Desktop/aidesk-backup-<date>`
3. Drag the new AIDesk to Applications and replace the old one, then do the steps above for the new build.

## Go back to an earlier build

Quit AIDesk and put the earlier app back. If nothing changed in the data format, it opens your data as it is. If a newer build did change it, the earlier one says the data was written by a newer AIDesk and changes nothing. Then quit it and put back the copy you made before the update, replacing the data folder; what you did after that copy is lost.

## Uninstall

1. Quit AIDesk and move it from Applications to the Trash. That leaves your history where it is, should you come back.
2. To remove the history too: `rm -rf ~/Library/Application\ Support/dev.aidesk.AIDesk`. This deletes every saved session, note and terminal recording, and it cannot be undone. The projects themselves are not touched.
3. The settings go with: `defaults delete dev.aidesk.AIDesk`.

AIDesk installs no helper, no background service and no login item, so nothing else stays running.

Open source licenses: `AIDesk.app/Contents/Resources/THIRD-PARTY-NOTICES.txt`.
