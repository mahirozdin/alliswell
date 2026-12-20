# Changelog

All notable changes to AllisWell are documented in this file.
Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) • Versioning: [SemVer](https://semver.org/).

This file holds the unreleased changes and the latest release; at each release the previous one moves to [docs/changelog/](docs/changelog/) (and every release's notes are on its GitHub Release).

## [Unreleased]

### Added

- **See how much storage you use.** On alliswell.space each person has 500 MB for file
  attachments. The sidebar shows how much is used, as a bar and a percentage, and on a phone it
  is the row under your account in Settings. Tap it to open Files. When the storage is full, new
  uploads are refused with a clear message; the files you already have stay. Self-hosted servers
  have no limit unless the operator sets `STORAGE_USER_QUOTA_MB`.

### Changed

- Restored the Glass layout and product screenshots on the English and Turkish homepages.

## [1.23.0] — 2026-11-29

### Added

- **A calendar widget for iPhone.** A new medium "Calendar" widget shows this month, Monday
  first, with the weekend in red and today circled. Days with an open task or a calendar event
  get a soft blue background. Tap it to open the app's month calendar on today's month.

### Changed

- **A roomier task widget on iPhone and Android.** The rows are wider and their titles a little
  larger. A task's completion circle now takes its project's color, so the dots before and after
  the title are gone. The date header shows the day and the clock at the same large size. The
  "+" button and the open-task count have moved out of the widget.
