# Changelog

All notable changes to AllisWell are documented in this file.
Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) • Versioning: [SemVer](https://semver.org/).

This file holds the unreleased changes and the latest release; at each release the previous one moves to [docs/changelog/](docs/changelog/) (and every release's notes are on its GitHub Release).

## [Unreleased]

### Added

- **A first step instead of an empty screen.** A new account's Home asks what to add first: a task
  (with an example you can edit), an alarm two minutes from now, or a note. Nothing is saved until
  you save it.
- **Today says when it is done.** When nothing overdue or due today is left open, Today ends with
  "Today's plan is done" and a link to Completed.
- **Completed shows your week.** It opens with "This week N · last week M", also offline, and
  Home's View menu on phones opens it directly.
- **Export everything.** Settings ▸ Data makes one zip of all your workspaces on your device, also
  offline: tasks (JSON and CSV), projects, tags and notes (Markdown). Attached files and pictures
  are not included.
- The sign-up screen offers Google and Apple wherever the sign-in screen does.
- Settings ▸ About has a switch for usage statistics, in the apps that send any. The privacy policy
  now lists exactly what is sent; your account id never is.
- **API and MCP:** list tasks by completion time with `completedFrom` and `completedTo`. API only:
  `GET /workspaces/:id/export/tasks` returns every task with its checklist, tags and repeat rule.
- **Self-hosting:** `cohort-report` shows, per week of sign-ups, how many people found a use for
  your server and came back. It only reads your own database, sends nothing and never shows a
  group smaller than five.

### Changed

- AllisWell asks for notification permission when you set your first alarm, not when you first open
  the app. Until then Settings says "Not asked yet" and lets you allow it.

### Fixed

- Tapping a reminder the server sent to your phone opens its task, even if you have to sign in
  first. Tapping one that stands for several tasks opens Home.
- Opening the app from a notification could show Home instead of the task when some settings, such
  as private notifications, were changed.
- The new-task form no longer adds an "hour before" reminder that has already passed.

## [1.24.0] — 2026-12-20

### Added

- **See how much storage you use.** On alliswell.space each person has 500 MB for file
  attachments. The sidebar shows how much is used, as a bar and a percentage, and on a phone it
  is the row under your account in Settings. Tap it to open Files. When the storage is full, new
  uploads are refused with a clear message; the files you already have stay. Self-hosted servers
  have no limit unless the operator sets `STORAGE_USER_QUOTA_MB`.

### Changed

- Restored the Glass layout and product screenshots on the English and Turkish homepages.
