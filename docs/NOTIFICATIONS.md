# NOTIFICATIONS — urgent, exactly-on-time delivery (Epic 07 design)

> Research requested in OPH-060: how AllisWell guarantees **highest-priority,
> exactly-on-time** delivery for urgent reminders on iOS and Android.
> This document is the binding plan for OPH-061…064; references at the bottom.
> Product requirements: BLUEPRINT §4.9 (reminder lifecycle), §8.2 (urgent UX:
> insistent, must be acknowledged), §8.3 (payloads carry IDs only).
>
> **Rev. 2026-07-18 (feedback round 6, OPH-138/139):** the first real device
> test (Sleep Focus on) exposed three gaps — no alarm at an urgent task's DUE
> time, no alarm sound at all, and normal reminders at `.active` buried by
> Focus. Fixed; §§1–2 now describe the shipped loudness model, the
> critical-alerts reality, and the AlarmKit path (OPH-140…143).
>
> **Rev. 2026-07-27 (feedback round 9, Epic 16 — the first real "I used the
> alarm" round):** the user armed an urgent task (due 22:45, remind 22:42) and
> got: a notification at 22:42 with the DEFAULT ding, the alarm bed at 22:44,
> **nothing at 22:45** (the task's own due time), a silent notification at
> 22:47, and a silent re-ring after a 5-minute snooze. Diagnosis and the binding
> answers: §2 (why a `timeSensitive` custom sound is not an alarm, and how it
> degrades silently), §2b (**AlarmKit was never wired into any Xcode target —
> the mute-switch-proof lane has never run on a device**), §2c (user-supplied
> sounds), §2d (Apple Watch), §5 (the user-configurable chain, the loudness
> contract, the 64-slot math), §6 (the alarm log — no more diagnosis from
> memory). Tasks: OPH-175…183.

## 0. Delivery model (why local notifications are the primary channel)

The replica already syncs every `reminders` row to the device (Epic 06), so
**each device schedules its own OS-level notifications from local data** —
no server round-trip at fire time, works fully offline, and exactness becomes
an OS-scheduling problem (solvable, below) instead of a push-latency problem
(unsolvable: FCM/APNs make no timing guarantees). Push arrives later (Epic 07
tail / v2) only as a *wake-up hint* — IDs only, never content (§8.3) — and as
a backup for devices whose local schedule went stale. The OPH-060 device
registry is the inventory of installs that may need those wake-ups.

**Amended for one platform (Epic 30, [ADR-0038](adr/0038-server-to-device-delivery.md)
§3): on the web the server IS the clock.** Every other platform has a way to ask
the OS to wake it at an instant; no browser has one, and a closed tab schedules
nothing. So a due web reminder is delivered by a push from the server at fire
time (OPH-315), and the service worker shows it (OPH-314) — which is a
delivery, not a schedule. The rule above is unchanged everywhere else: the
device stays the clock, and a push is a hint or a stale-device backup.
Staleness is one comparison — `notification_devices.last_seen_at` against
`reminders.updated_at` — so a device that synced after the change is never
pushed to, and never warns twice.

## 1. Android

**Exact scheduling.** Normal reminders use `AlarmManager.setExactAndAllowWhileIdle`
(fires at the requested instant even in Doze). **Urgent reminders use
`setAlarmClock`** — the strongest signal Android has: the system treats it as
a user-visible alarm clock, **never defers or batches it**, shows the alarm
status icon, and it is exempt from Doze/App Standby throttling. Through
flutter_local_notifications this maps to
`zonedSchedule(..., androidScheduleMode: AndroidScheduleMode.alarmClock)`
(urgent) and `.exactAllowWhileIdle` (normal). [1][2][3][9]

**Permissions (the hard part).**
- Android 12: `SCHEDULE_EXACT_ALARM` exists, granted by default.
- Android 13: still auto-granted for existing installs, revocable by user.
- **Android 14+: denied by default** — the app must send the user to the
  "Alarms & reminders" special-access screen (`ACTION_REQUEST_SCHEDULE_EXACT_ALARM`)
  and check `canScheduleExactAlarms()` before every schedule. [2]
- **`USE_EXACT_ALARM` — decided round 22 (OPH-304, [ADR-0037](adr/0037-android-exact-alarms-are-declared-not-begged-for.md)).**
  This entry used to say "decide at Play submission… keep it as a build-config
  option". It is decided: **both are declared.** Measured on an API 36
  emulator, the line above is not a policy note but our shipped reality —
  `dumpsys` showed the permission's holder list EMPTY for us at `targetSdk=36`,
  so every Android 14+ install had inexact alarms until the user went looking.
  With `USE_EXACT_ALARM` a fresh install reports `granted=true` and asks the
  user nothing. The two are not alternatives: `USE_EXACT_ALARM` exists from API
  33 and `minSdk` is 24, so the older half of the base still arrives through
  `SCHEDULE_EXACT_ALARM`. The cost is a Play **restricted-permission review** —
  declaration form, a video of the core feature, manual approval, and a refusal
  blocks publishing updates rather than just this feature. Submission material:
  [docs/store/exact-alarm-declaration.md](store/exact-alarm-declaration.md). [2][3]
- **Degradation:** if exact access is denied, fall back to
  `AndroidScheduleMode.inexactAllowWhileIdle` AND show a persistent in-app
  banner on urgent tasks ("alarms may be late — grant Alarms & reminders").
  Never fail silently.

**Doze details.** `…AllowWhileIdle` alarms are rate-limited to ~1 per 9
minutes per app in deep Doze — relevant to the urgent re-alert loop (§8.2):
re-alerts scheduled via `setAlarmClock` are NOT subject to that limit, so the
re-alert chain (below) always uses alarm-clock mode. [1][4]

**Ringing UX (shipped 2026-07-18, OPH-139).** The urgent channel is
**versioned `urgent_alarms_v2`** — Android channels are immutable after
creation, so shipping a real sound required a new id (v1 is deleted at
startup; never reuse a deleted id — it resurrects its frozen settings) [12].
The v2 channel: `IMPORTANCE_MAX`, category `ALARM`, the bundled 28 s alarm
bed (`res/raw/aw_alarm.m4a`) with **`AudioAttributes.USAGE_ALARM`** and
**`FLAG_INSISTENT`** (loops until the notification is opened/dismissed).

**Why USAGE_ALARM is the load-bearing choice** (AOSP `ZenModeFiltering`):
DND classifies a notification as an *alarm* by its category/audio-usage, not
by which API scheduled it — so the urgent channel **rings through default
DND** (the "Alarms" exception ships enabled) and its sound routes to the
**alarm stream**: it rings at alarm volume even when the ringer is muted.
`canBypassDnd` (Notification Policy access) remains the heavier fallback if
the user disabled DND's Alarms exception. OEM DND implementations can
deviate — device pass in OPH-140. [13]

A full-screen "alarm ringing" activity (like Clock apps) needs
`USE_FULL_SCREEN_INTENT`: on Android 14+ it is special access, auto-granted
only to calling/alarm apps and policed by a Play Console declaration
(enforced since 2025-01-22). Gate on `canUseFullScreenIntent()`, request via
`ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT`, and degrade to a heads-up
notification when denied. Android 15/16 added no new rules beyond the
Android 14 set (checked 2026-07-18); the Android 15+ "notification cooldown"
user setting dampens rapid successive notifications but not one insistent
loop. [5][6]

**Reboots.** `RECEIVE_BOOT_COMPLETED` + flutter_local_notifications'
boot receiver re-schedule everything from the replica on startup.

## 2. iOS

**Exact scheduling.** `UNCalendarNotificationTrigger` /
`UNTimeIntervalNotificationTrigger` fire on time — iOS has no Doze-style
deferral for local notifications. The real constraint is the **64 pending
local notifications cap** (oldest beyond 64 are dropped): a scheduling-window
manager keeps only the nearest ~40 reminder fire-times + re-alert slots
scheduled, and re-fills the window on every app foreground, sync apply, and
`BGAppRefresh` pass. [7][8]

**Priority (revised 2026-07-18, OPH-139).** ALL reminders now set
`interruptionLevel = .timeSensitive` — delivered immediately, lights the
screen, breaks through Focus (incl. Sleep, whose Time-Sensitive allowance
ships on by default; user-revocable per-app and per-Focus). The original
`.active` level for normal reminders was wrong in practice: any Focus mode
buried them silently, and a reminder the user gave a clock time to is
time-sensitive by definition. Requirements: the
`com.apple.developer.usernotifications.time-sensitive` entitlement (in
`Runner.entitlements`; self-service, no Apple approval) — without it iOS
silently demotes to `.active`, so **verify the provisioning profile actually
contains it** on any signing change (most common silent failure). [10][11]

**Sound (shipped 2026-07-18).** Notification sounds must be bundled, ≤30 s
(longer falls back to the default ding), Linear PCM/IMA4/µLaw/aLaw in
aiff/wav/caf. Urgent alarms ship a 28 s ima4 caf
(`ios/Runner/Resources/aw_alarm.caf`, wired into the pbxproj Resources
phase); normal reminders keep the default sound. Normal/time-sensitive
sounds play at RINGER volume and are silenced by the mute switch — only
critical alerts (below) or AlarmKit (§2b) get past hardware silence. [14]

**Round 9: the two silent-failure modes (2026-07-27).** The round-9 report
("first quiet, then music, then silence") is not explainable from our payloads —
every slot of an urgent chain ships the same content (`sound: aw_alarm.caf`,
`interruptionLevel: .timeSensitive`, urgent category). Two documented OS
behaviours can produce exactly that pattern, and both are now designed against:

1. **The sound name may not resolve at delivery time.** `UNNotificationSound`
   resolves a name against the app container's `Library/Sounds` folder first and
   the app bundle second; when it resolves to nothing the system **substitutes
   the default sound** (and there is a long tail of reports of this failing
   intermittently after installs/upgrades). A 28 s custom bed silently becoming
   a ding is exactly what the user described at 22:42. → OPH-176 verifies
   resolvability at initialize and says so in Settings; it never assumes.
2. **The mute switch / ringer volume silences the whole lane.** A
   `timeSensitive` notification is *delivered* through Focus, but its sound is
   still a notification sound: hardware silence wins. Nothing in the
   notification lane can fix this — this is the entire reason AlarmKit (§2b)
   is the primary iOS lane from round 9 on, not a nice-to-have.

**The loudness contract (binding, round 9).** An urgent alarm's **every** slot —
the first, each repeat, and every post-snooze re-ring — carries the alarm sound
and the alarm-grade delivery of its platform. There is no "quiet first slot":
that shape was never designed, and a user cannot be expected to model it. The
only user-visible loudness distinction is urgent (alarm) vs normal reminder
(reminder sound, §2c).

**Critical alerts** (`com.apple.developer.usernotifications.critical-alerts`
— bypasses the mute switch, DND and every Focus, at an app-chosen absolute
volume) require a per-app entitlement Apple grants for health/safety/
security use cases. **Research 2026-07-18: task managers are effectively
refused** — Apple rejected an alarm-clock feature twice with "this API is
not designed for the use you've identified"; approved categories are
medical (Dexcom-class), public safety, home security, ops paging. The code
path SHIPS anyway (OPH-139), gated the only safe way:
`requestPermissions(critical: true)` is harmless without the entitlement
(the standard prompt is unaffected; the extra critical prompt never
appears), and delivery upgrades to `.critical` + `criticalSoundVolume: 1.0`
ONLY when `checkPermissions().isCriticalEnabled` reports the
entitlement+user grant — an unentitled critical-sound payload degrades to
standard delivery and can lose the sound outright, so it is never sent
blind. Application form (Account Holder):
<https://developer.apple.com/contact/request/notifications-critical-alerts-entitlement/>
— justification: urgent task alarms are user-armed, acknowledged-or-ring
safety notifications; expect refusal, treat AlarmKit as the real path
(OPH-141/142). [11][15]

**Re-alert loop without background execution.** iOS gives no reliable
background timer, so "re-alert until acknowledged" is **pre-scheduled as a
chain**: fire at T, T+2m, T+5m, T+10m… Acknowledge/complete/snooze cancels the
chain locally (and via sync on every other device — reminder status changes
already replicate). Android uses the same chain model for symmetry. **Round 9:
the chain's shape is no longer a constant — it is a user profile, and its cost
against the 64 cap is stated in the UI (§5).**

## 2b. AlarmKit — the iOS 26+ answer to the mute switch (OPH-141)

Research 2026-07-18: pre-iOS 26 alarm apps (Alarmy et al.) get loud on muted
phones via a background-audio-session trick (`UIBackgroundModes: audio` +
`.playback` ignoring the silent switch) — fragile, battery-hungry, dies on
force-quit, and against the spirit of the mode; not for us. **iOS 26's
AlarmKit** is Apple's sanctioned path: third-party alarms with Clock-grade
presentation whose alert "breaks through silent mode and the current Focus"
— full-screen alert, Lock Screen/Dynamic Island UI, snooze — **no special
entitlement**, only user authorization (`AlarmManager.requestAuthorization`,
`NSAlarmKitUsageDescription`) plus a Live Activity presentation. No Flutter
plugin support → native Swift bridge, real-device work (same constraints as
Epic 12). Binding plan lives in TASKS OPH-141: AlarmKit becomes the URGENT
lane on iOS 26+, the OPH-139 time-sensitive delivery stays as the < 26 and
non-urgent lane, and the planner remains the single source of truth (the
gateway diff must cancel AlarmKit alarms on acknowledge exactly like
notifications). [16]

**Round 9 status check — the lane had never run (2026-07-27).** The Dart lane
(`planAlarmKitAlarms`, the host seam, the scheduler's second set-diff) and
`ios/Runner/AlarmKitBridge.swift` exist and are unit-tested, `NSAlarmKitUsageDescription`
is in `Info.plist` — but **the Swift file is in no Xcode target and `AppDelegate`
never constructs the bridge** (`ios/Runner/ALARMKIT_SETUP.md` says so itself).
So `isSupported()` throws `MissingPluginException` → `false` → every urgent alarm
has been served by the notification lane, which cannot beat hardware silence.
**This is the root cause of round 9 #8**, and OPH-182 is the fix.

**What round-9 research added to the wiring plan** (sources [16][17][18]):

- **A widget extension is effectively required.** AlarmKit renders its
  countdown/paused/alert presentations through ActivityKit: the app needs a
  widget extension exposing `ActivityConfiguration(for: AlarmAttributes<AWAlarmMetadata>.self)`
  and **`NSSupportsLiveActivities = YES` in BOTH Info.plists** (app + extension);
  without one, alarms can be dismissed unexpectedly by the system. AllisWell
  already ships `ios/AllisWellWidget` (Epic 12) — the Live Activity goes there,
  and the metadata type must compile into both targets.
- **Custom sounds are supported** — `AlertConfiguration.AlertSound.named(...)`,
  resolved from the app bundle or the container's `Library/Sounds` (§2c), so the
  same installed ringtone serves both lanes. Early iOS 26 releases had reports of
  container-hosted sounds not playing; verify on the device pass and fall back to
  the bundled bed.
- **Apple Watch and Standby are part of the deal** — Apple describes AlarmKit
  alarms as reaching the Lock Screen, Dynamic Island, Standby **and Apple Watch**
  (§2d).
- **Alarm count is limited but undocumented** — keep the AlarmKit lane windowed
  to the soonest N alarms (as the notification lane is) and log rejections (§6).

### 2b.1 Wired — what the iOS 26.2 SDK actually looks like (2026-07-28, OPH-182)

The lane is **connected and compiled**: `AlarmKitBridge.swift` is in the Runner
target, `AppDelegate` constructs it, `ios/Shared/AWAlarmShared.swift` compiles
into BOTH the app and the widget extension, `ios/AllisWellWidget/AWAlarmLiveActivity.swift`
provides the `ActivityConfiguration(for: AlarmAttributes<AWAlarmMetadata>.self)`,
and `NSSupportsLiveActivities` is in both Info.plists. Verified from the build
products, not from the source tree — the round-9 lesson, applied to its own fix:
`Runner.debug.dylib` and the `.appex` both weak-link `AlarmKit.framework`, and
both carry an `AppIntents` metadata bundle.

The bridge had been written against the WWDC-shaped API. Five things differ in
the shipping SDK, and each one changed the design:

| Draft assumed | iOS 26.2 SDK | Consequence |
| --- | --- | --- |
| `AlarmAttributes(...)`, `AlarmConfiguration(...)` | both **generic** over `Metadata: AlarmMetadata` | the metadata type must be nameable in every target that builds or renders an alarm |
| `alarm.attributes.metadata` recovers our id | `Alarm` exposes only `id`, `schedule`, `countdownDuration`, `state` | the deterministic **id ↔ UUID round trip is the only recovery path**; `scheduledIds` decodes the namespace-tagged UUID back to an integer |
| `alarm.state == .stopped` signals Onayla | `State` is `scheduled / countdown / paused / alerting` — a stopped alarm simply disappears | button presses must arrive as **`LiveActivityIntent`s**, not by watching state |
| `await AlarmManager.shared.alarms` | a **throwing property**, not async | — |
| one method per OS, split by `@available` | Swift rejects overloads that differ only by availability | one implementation per channel method, `if #available` **inside** it |

**Buttons work while the app is dead**, which is the whole point of the lane and
the sharpest constraint on it: iOS performs the alert's intent in a background
launch, long before (or entirely without) a Flutter engine. So `AWAlarmStopIntent`
/ `AWAlarmSnoozeIntent` write into an **App Group queue** (`AWAlarmActionQueue`,
capped at 32 so a cold launch cannot replay a year of alarms), and Dart asks for
it (`drainPendingActions`) as soon as it has a handler and again on every
foreground. Pushing straight down the channel would drop precisely the
acknowledgement that matters — the alarm that woke someone at 03:00.

**Snooze is `.custom`, not `.countdown`** — a deliberate deviation from the
OPH-182 plan, for two reasons (ADR-0015 decision 9): a native countdown would re-present
an alarm the planner ALSO reschedules (two alerts for one snooze), and a snooze
the OS owns is invisible to the task row (OPH-177's "Ertelendi — 22:52") and to
every other device. The alert's one snooze button is the **first preset in the
user's own snooze order** (OPH-179 N4) and is labelled with it, so the button
says what it will do; the reminder settings screen states this.

**Everything crossing the channel is pre-localized by Dart** — button text
included. A Swift-side `"Onayla"` literal is the round-9 bug in miniature.

**The cap is 8** (`kMaxAlarmKitAlarms`), the nearest alarms first. Since the
ceiling is undocumented and the API answers `maximumLimitReached` rather than a
number, the log is how we will learn the real one. What does not fit **keeps its
notification chain** — which is why the planner takes a SET of AlarmKit-covered
reminder ids rather than a "urgent lives elsewhere" flag; a bare flag would let
an over-limit urgent alarm fall between the two lanes. Both the overflow and any
`limit_reached` refusal are written to the alarm log, and a refusal is recorded
as `degraded`, never as `scheduled` (§6).

### 2b.2 The lane leak — why urgent alarms went quiet (round 19, OPH-276)

Round 19's report was "urgent alarms stopped ringing on my iPhone". The cause was
in the **arbitration between the two lanes**, not in either lane.

`planNotifications` takes a set of reminder ids to skip, because an alarm on
AlarmKit must not also ring as a notification. That set was built from
`planAlarmKitAlarms`' output — the alarms we **intended** to hand over. So an
alarm AlarmKit then **refused** at runtime was scheduled on neither lane: the
alarm log recorded a `degraded` row and nothing ever rang. §2b.1's own sentence
("what does not fit keeps its notification chain") was true of the *cap*, which
`planAlarmKitAlarms` applies before returning, and false of every other way this
lane can say no — `limit_reached`, a grant revoked in Settings, any
`PlatformException`, or a `scheduledIds` call that throws.

**The rule now: the skip set is what AlarmKit ACCEPTED**, never what we asked
it to take. `_applyAlarmKit` converges the lane first and returns the reminder
ids it actually holds. When it cannot even read its own state, it returns the
empty set — if we do not know what that lane holds, we must not tell the other
lane to skip anything; two quiet alarms is a worse failure than one loud one.

Three neighbouring silences were fixed with it, all of the same shape — an error
that stopped work without stopping anything from *looking* fine:

- **One bad request aborted the pass.** `_apply`'s loops sat inside a single
  outer `catch`, so one throwing `schedule()` left every later alarm in that
  pass unscheduled until the next replica change. Each call now stands alone and
  a failure is a log row, not an exit.
- **A failed `initialize` was permanent.** `start()` returned on any throw, so
  the alarm subscription was never created and the device scheduled nothing for
  the rest of the session. It now records and subscribes anyway; `_apply`
  retries `initialize` every pass.
- **The grant was read once.** `_alarmKitActive` was set at start and never
  re-read, so revoking the permission in Settings left urgent alarms routed to a
  lane that would refuse them. There is now a non-prompting `isAuthorized`
  bridge method (`AlarmManager.shared.authorizationState`), consulted every pass.

**And the window only moved when the replica did.** §2 has always said the
scheduling window re-fills "on every app foreground, sync apply, and
`BGAppRefresh` pass". Only the middle one was true. A week in which no task was
edited was a week in which the 40-slot window never advanced. There is now an
`AppLifecycleListener` and a six-hour heartbeat, both injected as a seam so a
pure scheduler test needs no `WidgetsBinding`.

### 2b.3 AlarmKit channel contract v2 (#46–#49, 2026-11-12)

The single agreement between the Dart lane (`lib/src/notifications/alarmkit.dart`, `scheduler.dart`,
`actions.dart`) and the Swift lane (`ios/Runner/AlarmKitBridge.swift`, `ios/Shared/*`). When this
text and a task brief differ, this text wins and the other side adapts; a change to the contract
edits this section in the same commit. Decisions behind it: ADR-0015 revision 2026-11-12,
[ADR-0068](adr/0068-urgent-alarms-in-one-minute-ring-as-one.md). §2b.1's "Dart drains, native
pushes `onAlarmAction`" is replaced by the pull model below; everything else in §2b.1 stands.

**Channel** `alliswell/alarmkit` (`MethodChannel`). Every AlarmKit call stays under
`#if canImport(AlarmKit) && os(iOS)` and `@available(iOS 26.0, *)`. A platform without the bridge
answers `MissingPluginException` / `notImplemented`, and Dart then behaves exactly as before
(`UnsupportedAlarmKitHost`: Android, web, Windows, Linux).

#### Identity (both sides, byte for byte)

| Name | Formula |
| --- | --- |
| `fnv1a(s)` | FNV-1a 32-bit over the **UTF-16 code units** of `s`: `h = 0x811c9dc5`; per unit `h ^= unit; h = (h * 0x01000193) & 0xffffffff`; result `h & 0x7fffffff` (Dart `notificationIdFor`, `gateway.dart`) |
| `fireAtMs` | UTC epoch ms floored to the whole second: `ms - ms % 1000` (Swift computes it from `Date` without floating error) |
| `members` | the alarm's task ids, de-duplicated and sorted by code unit; a single alarm has one member. The member key is `taskId`, never `reminderId` |
| `id` | `fnv1a("akv2\|" + members.join(",") + "\|" + fireAtMs)` — `fireAtMs` as a decimal integer |
| `fp` | `fnv1a("fp1\|" + title + "\|" + body + "\|" + (soundName ?? "") + "\|" + stopLabel + "\|" + snoozeLabel + "\|" + snoozePreset)` |
| UUID | unchanged: 8-byte namespace `A1 15 00 00 A1 15 00 00` + `id` big-endian (`uuid(for:)`) |

A group ([ADR-0068](adr/0068-urgent-alarms-in-one-minute-ring-as-one.md)) = every urgent
occurrence in one UTC minute (`floor(ms / 60000)`); its `fireAtMs` is the earliest member's.

#### Dart → native methods

| Method | Arguments | Result |
| --- | --- | --- |
| `isSupported`, `requestAuthorization`, `isAuthorized`, `timeSensitiveEnabled` | — | unchanged (`bool`; `timeSensitiveEnabled` `bool?`) |
| `schedule` | today's keys `id, title, body, fireAtMs, taskId, reminderId, stopLabel, snoozeLabel, snoozePreset, soundName` **+** `members: [String]`, `fp: int`. `fireAtMs` is floored; `taskId` = first member and `reminderId` stay for an older native side | `null`; errors `limit_reached`, `schedule_failed`, `bad_args` (unchanged). Writes a ledger record `origin: "dart"` (replacing any record with that `id`) |
| `cancel` | `{id}` | `null`; also removes the ledger record |
| `stop` **(new)** | `{id}` | `{stopped: bool, cancelled: bool, error: String?}` — `AlarmManager.stop`, `cancel` when stop throws; the ledger record is removed either way |
| `scheduledAlarms` **(new)** | — | `[{id, fp, state, members, fireAtMs, origin, eventId}]`; `state` ∈ `scheduled` `countdown` `paused` `alerting`. An OS alarm with no ledger record: `members: []`, `fp: 0`, `origin: "dart"`, `fireAtMs` from its fixed schedule. Ledger records the OS no longer holds are pruned on read; the OS list is read under the ledger lock, so a record confirmed meanwhile is never pruned against an older list |
| `scheduledIds` | — | `[int]`, derived from `scheduledAlarms` (kept for older callers) |
| `pullPendingActions` **(new)** | — | `[event]` (shape below), sorted by `pressedAtMs`, **not removed** |
| `ackActions` **(new)** | `{eventIds: [String]}` | `null`; removes those queue entries, unknown ids ignored |
| `clearFallbacks` **(new)** | `{eventIds: [String]}` | `null`; removes pending and delivered fallback requests of those events (identifier below) |
| `pullFailures` **(new)** | — | `[failure]` (shape below); the returned rows are removed |
| `drainPendingActions` | — | iOS: a no-op kept for an older Dart (removes nothing). macOS: legacy drain, see below |

**Native → Dart:** `onActionsPending` with no arguments — sent when an intent enqueues in a live
process and on `didBecomeActive`. Dart pulls on: the host attaching, every `onActionsPending`,
every resume, and before each AlarmKit plan pass. Nothing else is pushed.

**Legacy and macOS.** If `pullPendingActions` answers `notImplemented` / `MissingPlugin`, Dart keeps
today's path: call `drainPendingActions` and handle `onAlarmAction {actionId, payload}` pushes.
The macOS bridge (`macos/Runner/MainFlutterWindow.swift`) stays on that path; because
`AWWidgetCompleteIntent` now enqueues v2 entries, its drain must read them (a v2 `complete` →
`actionId: "complete"`, payload `{taskId, reminderId: ""}`) instead of skipping anything that is
not `[String: String]`.

#### Action event (queue entry v2; also Dart's `NotificationEvent` fields)

| Field | Type | Meaning |
| --- | --- | --- |
| `eventId` | String | unique; native: `UUID().uuidString`; notification lane: none — `flutter_local_notifications` hands over no delivery timestamp, and it delivers each response once, so a notification tap stays receipt-less (today's path); in-app: a fresh id. Key of `action_receipts` |
| `action` | `snooze` · `acknowledge` · `complete` | what to apply |
| `taskIds` | [String] | the members it applies to, de-duplicated |
| `untilMs` | int? | snooze target, floored to the second. Dart writes a native (`origin: alarmkit`) value **unchanged** |
| `preset` | String? | only on an entry converted from v1 (no `untilMs`): Dart computes the target from `pressedAtMs` |
| `occurrenceFireAtMs` | int? | the instant of the occurrence that rang; `acknowledge` acknowledges each member's active urgent reminder at that instant (same UTC minute for a group). An in-app list spanning several minutes sends none and names its rows in `payload.reminderIds` instead; exactly those are acknowledged |
| `pressedAtMs` | int | press time, UTC ms; the apply order |
| `origin` | `alarmkit` · `widget` (native) · `inapp` · `notification` (Dart only) | source; `alarmkit` → alarm-log lane `alarmkit` |
| `alarmId` | int? | the AlarmKit id that rang |
| `newId` | int? | the alarm the native snooze scheduled |
| `scheduleOutcome` | `ok` · `limitReached` · `failed` ? | native snooze only |
| `stopOutcome` | `stopped` · `cancelled` · `failed` ? | native snooze only |

Order on the Dart side: pull → per event one transaction (`insertReceiptIfAbsent(eventId)`; false
⇒ no-op; model write; outbox) → `ackActions([eventId])` after the commit → `pullFailures` into the
alarm log (`degraded`, lane `alarmkit`) → after the next plan pass, `clearFallbacks` for applied
snoozes whose `scheduleOutcome` is not `ok` — unless that pass failed to schedule a notification for
one of the snooze's tasks: then the fallback may be the only delivery left, and it waits for a pass
that succeeds. Until then the plan's cancel-the-extras diff skips the fallback's id (the plugin
lists it, no plan holds it), for every failed snooze a pull has seen, applied or not. Such a snooze is acked only after its `clearFallbacks`:
until then its queue entry is what remembers the clear, so a process killed in between redelivers
it (a no-op through its receipt) and the next launch's plan clears the fallback.

#### App Group keys (`group.com.alliswell.alliswell` UserDefaults)

| Key | Value | Rules |
| --- | --- | --- |
| `aw.alarmkit.ledger` | array of `{id: int, fp: int, members: [String], fireAtMs: int, origin: "dart"·"native", eventId: String?}` | one record per `id`; written by `schedule` (`dart`) and by a successful native snooze (`native` + `eventId`; published ahead of its alarm with `pendingUntilMs`, which keeps it through a prune until that instant while the OS does not list the alarm yet); removed by `cancel`, `stop` and the stop intent |
| `aw.alarmkit.failures` | array of `{eventId, atMs, stage: schedule·stop·cancel·fallback, code: maximumLimitReached·other, message}` | ring of the last 50 |
| `aw_alarm_pending_actions.<eventId>` | one v2 event per key (+ store-only `queuedAt`, the tie order) | kept until `ackActions`; cap 32 (oldest dropped only when full). One key per event because the app and the widget extension are separate processes: an enqueue sets only its own key and an ack removes only the keys it names, so neither can drop the other's entry (no shared list is rewritten). The list key `aw_alarm_pending_actions` an earlier build wrote is moved to per-event keys on the first read; a v1 entry `{actionId: "acknowledge"·"complete"·"snooze:<preset>", taskId, reminderId}` is rewritten as v2 then (new `eventId`, `pressedAtMs` = read time, `taskIds: [taskId]`, `preset` for a snooze) so its `eventId` is stable. The macOS drain reads both |

#### Intents (`ios/Shared`)

| Intent | Parameters | `perform()` |
| --- | --- | --- |
| `AWAlarmStopIntent` | `taskIds: [String]`, `alarmId: Int`, `fireAtMs: Int`; legacy `taskId`, `reminderId` (optional) | enqueue `acknowledge` with `occurrenceFireAtMs = fireAtMs`; remove the ledger record (AlarmKit stops the alert itself) |
| `AWAlarmSnoozeIntent` | `taskIds`, `alarmId`, `fireAtMs`, `title`, `body`, `soundName` (`""` = system sound), `stopLabel`, `snoozeLabel`, `preset`; legacy `taskId`, `reminderId` | the steps below; `supportedModes = .background`, `openAppWhenRun = false`, `authenticationPolicy = .alwaysAllowed`; never throws, always `.result()` |
| `AWWidgetCompleteIntent` (`ios/AllisWellWidget/AllisWellWidget.swift`; iOS and macOS widget) | `taskId` | enqueue v2 `complete`, `taskIds: [taskId]`, `origin: "widget"`; then `markAWSnapshotDone` + reload as today |

`AWCompleteTaskIntent` in `ios/Shared` is unused legacy; delete it or leave it untouched.

`schedule` builds both intents from its arguments (`taskIds = members`, `alarmId = id`). An alarm
scheduled by a build before this contract carries only the legacy parameters: `taskIds =
[taskId]`, and with no `alarmId` the snooze stops every `.alerting` alarm in our namespace, skips
the native schedule (`scheduleOutcome: failed`, message `legacy-intent`) and adds the fallback.

**Native snooze, in order:** (1) `eventId`, `pressedAtMs = now`. (2) Target `T`: `5_min` +5 min,
`30_min` +30 min, `1_hour` +1 h, `tomorrow_morning` 09:00:00 local on the calendar day after the
press (also when pressed before 09:00 — today's Dart rule); floored to the second. (3) **+1 min
rule (native only):** while the ledger holds a record with `id ≠ alarmId` whose
`floor(fireAtMs / 60000)` equals `floor(T / 60000)`, `T += 60 s` — at most 30 times, then keep `T`.
Dart never shifts. (4) `newId`, `fp` from the intent's parameters and `T`; schedule `.fixed(T)`
with the same presentation and new intents (`alarmId = newId`, `fireAtMs = T`) → outcome.
(5) **Always** `stop(alarmId)`; `cancel` if stop throws; both recorded, independent of (4).
(6) If (4) failed: one `.timeSensitive` `UNNotificationRequest` at `T` whose identifier is the
decimal of its plugin id `NotificationId = fnv1a("aw.fallback.<eventId>")` (31-bit) — the plugin
lists a pending request under `NotificationId` and cancels `String(id)`, so sign-out's gateway
cleanup removes it like any other notification;
category `aw_urgent`, `userInfo` carrying the keys `flutter_local_notifications` marks its own
notifications with (confirm against the plugin version in `pubspec.lock`) and `payload` =
`{"taskId": first, "taskIds": [...], "eventId": ...}`, so its buttons reach the same Dart handler; that
receipt-less handler applies a button to every id in `taskIds` (one snooze target for the group;
`acknowledge` = each member's urgent reminder due by the tap), and a plain tap opens Home when there are several (§2h).
(7) Each failing stage → `aw.alarmkit.failures`. (8) Enqueue the `snooze` event (`untilMs = T`,
`occurrenceFireAtMs = fireAtMs`, `alarmId`, `newId`, both outcomes). The `native` ledger record is
published **before** the schedule in (4), with `pendingUntilMs = now + 60 s` — the daemon can list
the new alarm while `schedule` is still awaited, and a plan reading it with no record would cancel
it as a stray; it is confirmed (lease cleared) when (4) succeeds and taken back when (4) fails. A
group snooze or stop is one event for every member.

**Plan pass (Dart):** pull and apply first; then for each `scheduledAlarms` row — `alerting` and
some member still due at that minute (and inside the stale window) → untouched; `alerting`,
`origin: native` and its `eventId` without a receipt from before this pass's drain (inside the
stale window) → untouched, the model has not seen that snooze yet; `alerting`
otherwise → `stop`, **never** `cancel` (no ledger record: only after the stale window);
`origin: native` whose `eventId` has no receipt yet → untouched; `id` not desired → `cancel`;
desired with another `fp` → `cancel` + `schedule` under the same `id`; desired and missing →
`schedule`, unless the rows left untouched already cover every reminder it carries (a grouped
minute replanned while it rings: the members still ahead are on the ringing alarm). A receipt counts only once the list the pass plans from carries its write: a commit outside
the pass's own drain (a pull on resume or `onActionsPending`) reads as "no receipt" until the replica
next emits (`noteEventApplied`, OPH-454).

#### Shared fixtures (Dart writes them with `UPDATE_FIXTURES=1`; Swift reads only)

| File | Shape | Dart test | Swift test (`ios/RunnerTests`) |
| --- | --- | --- | --- |
| `apps/app/test/fixtures/alarmkit_identity_cases.json` | `{cases: [{name, members, fireAtMs, title, body, soundName, stopLabel, snoozeLabel, snoozePreset, expect: {fireAtMs, id, fp}}]}` — input `fireAtMs` may carry ms; ≥ 12 cases (Turkish letters, a surrogate pair, null and empty sound, unsorted and duplicated members) | `test/notifications/alarmkit_identity_test.dart` | `AlarmIdentityTests.swift` |
| `apps/app/test/fixtures/snooze_preset_cases.json` | `{cases: [{name, now, preset, until}]}` — local wall-clock ISO strings without offset; every preset, `tomorrow_morning` before and after 09:00 and across a month end; no case crosses a DST change | `test/notifications/snooze_preset_parity_test.dart` | `SnoozeTargetTests.swift` (`testBaseTargetMatchesDartFixture`) |

The +1 min rule has no Dart counterpart and no shared fixture; Swift tests it alone
(`SnoozeCoreTests.swift`, `AlarmLedgerTests.swift`). A fixture field may be added, never renamed.

## 2c. User-supplied sounds — what is actually possible (round 9, OPH-181)

Round 9 asks for a user-selectable ringtone, uploadable through our own storage.
The constraints are hard and platform-specific:

- **iOS.** `UNNotificationSound(named:)` looks in `<app container>/Library/Sounds`
  first, then the app bundle (an app-group container also works) — so a
  **downloaded** file CAN be a notification sound: fetch it (presigned GET,
  ADR-0011 pipeline), write it to `Library/Sounds/<hash>.caf`, reference it by
  name. Format rules are unforgiving: **≤ 30 s**, aiff/wav/caf carrying Linear
  PCM, MA4/IMA4, µLaw or aLaw. **mp3/m4a will not play** — an unusable upload
  must be refused (with the reason) at upload time, or it becomes a silent alarm
  at 03:00. Server-side transcoding (ffmpeg) is parked in the backlog.
- **Android.** Notification channels are immutable after creation, so a sound
  change means a **new channel per sound** (`urgent_alarms_v3_<hash>`), with
  stale channels deleted and the count kept bounded. Sound is a `Uri` on the
  channel, and `USAGE_ALARM` must stay for the alarm-stream/DND behaviour (§1).
- **In-app bed (`AlarmFeedback`, OPH-180).** The foreground ring screen plays
  through our own player, so it accepts any format the platform can decode and
  is the honest home for an mp3 the OS lane would refuse.
- **Selection storage.** The ringtone LIBRARY is workspace-wide (files, so every
  device can pick the same file); the SELECTION is device-local, like
  `notification_privacy` and the reminder profile (§5). A server-side settings
  store is backlog.

**Shipped 2026-07-28 (OPH-181).** Catalogue: the 28 s bed (bundled in the iOS
app since round 6) plus two short tones, each existing as a Flutter asset (the
in-app bed), a `res/raw` resource (Android channels) and a `.caf` (iOS). The
`.caf` files are **installed into `Library/Sounds` at runtime**, which is the
whole trick: iOS resolves the container first, so adding a sound — ours or the
user's — needs no Xcode work. Uploaded sounds are ordinary workspace files in a
reserved "Zil sesleri" folder, downloaded and installed when selected; the
resolution guard OPH-176 deferred lives here, checking the installed file really
exists and recording a `degraded` event instead of letting iOS silently
substitute its default ding. The chosen sound name is part of each
notification's content hash, so changing a sound RESCHEDULES rather than
applying to the next alarm only, and each (lane, sound) pair gets its own
Android channel because channels are immutable. Android's one honest boundary:
an uploaded file cannot be a channel sound without a FileProvider (backlog), so
there it plays in the in-app bed while notifications keep a bundled sound — said
in the picker.

## 2d. Apple Watch (round 9, OPH-183)

- **Mirroring is free and needs no watchOS target**: iPhone notifications are
  forwarded to a paired, unlocked watch while the phone is locked. Sound/haptic
  strength for our app is the **user's** setting (Watch app → Sounds & Haptics);
  watchOS 26 also auto-adjusts alert volume to the surroundings, and the
  "Prominent" haptic pre-announces alerts with an extra tap. So a watch owner
  already gets a wrist tap for every alarm — worth SAYING in the app (a help
  line in the reminder settings) instead of building anything.
- **AlarmKit alarms are stated to reach the watch** (§2b) — this is the main
  reason the watch story rides OPH-182's device pass rather than a separate
  build.
- **A watchOS companion target buys only three things**: a custom long-look
  notification UI, `WKInterfaceDevice.play(.notification)` haptics we control,
  and a complication. It also buys a second signing/review surface. Decision
  rule (OPH-183): measure mirroring + AlarmKit on a real watch first; open a
  companion epic only if that proves insufficient.
- **Shipped 2026-07-28**: the help line is in the reminder settings screen
  (`reminderSettings.watchTitle/watchSub`) — mirroring is free, the sound and
  haptics are a Watch setting. That is the whole deliverable that does not need
  hardware; the measurement, and therefore the companion decision, waits for a
  real watch on OPH-182's device pass.

## 2e. Diagnostics you can act on (round 19, OPH-277)

The report ended with the sentence this section exists for: *"if it is a
permission problem it should at least warn me, and I should be able to know
where to open it."* Two things were missing and they compounded.

**The probe was throwing away most of the answer.** `checkPermissions()` returns
six facts in one object; `alarmSupport()` kept two. A phone with notifications
ON and **sound OFF** reported "ready to ring" — the exact sentence round 19
proved wrong. `AlarmSupport` now carries `soundEnabled`, `alertEnabled`,
`provisionalOnly`, `alarmKitAuthorized` and `pendingCount`, plus
`timeSensitiveEnabled` over the Runner bridge — the plugin does not surface
`UNNotificationSettings.timeSensitiveSetting`, and §2 has called Time Sensitive
"the most common silent failure" since the entitlement was added while nothing
was checking it. It rides `AlarmKitBridge.swift` because that is the only Runner
source already in the Xcode target; a second file means `project.pbxproj`
surgery, which this repo has a scar from.

**The warning that did appear could not fix anything.** The Home banner's tap
re-ran `requestPermissions()`, and iOS never shows that prompt twice — so once
the user had answered, the "Fix" button was inert. It now opens a sheet that
names the switch, writes the steps, and deep-links `app-settings:`.

**On the web that link was a dead tab (#19).** No browser knows `app-settings:`,
and `url_launcher` on the web opens a tab for an unknown scheme instead of
failing, so the sheet's "best effort" fallback never ran. A browser's refusal is
now three problems, each with the button that can actually do something: never
asked (`webPermissionPrompt` — the button asks), blocked (`webPermissionBlocked`
— the steps name the address bar's site-info icon and the button only checks
again, because a browser never re-prompts), and no web push at all
(`webUnsupported` — the Home Screen on an iPhone, a current browser elsewhere,
and no button). Which action a problem gets is one exhaustive switch in the
sheet, so a new problem cannot fall through to the iOS page.

The cascade itself (`AlarmSupport.worstProblem` → `AlarmProblem`) lives on the
model rather than in the two widgets that render it. The banner and the Settings
row each carried their own two-branch `if`; the five conditions this round added
would have been five chances for them to disagree about which problem to name.

**Delivery is now recorded, honestly.** iOS gives an app no delivery callback
for a local notification nobody tapped, which is why "did it actually go off?"
was unanswerable and this report could not be investigated. It is answerable
*indirectly*: a request we scheduled and did not cancel leaves the pending queue
for exactly one of two reasons.

| Left the queue | Fire time | Row | Means |
| --- | --- | --- | --- |
| yes | passed | `delivered` | the OS presented it |
| yes | still ahead | `dropped` | the OS threw it away — iOS keeps only the 64 soonest and prunes the rest in silence |

Neither says how LOUD it was; nothing on iOS can. Paired with the permission
probe, "scheduled → delivered, sound off" is a complete answer where there used
to be none. Settings ▸ Notifications can also arm a **test alarm** 15 seconds
out, through `schedule` rather than around it — a rehearsal on a different code
path would be a rehearsal of the wrong thing.

## 2f. A missed alarm is not a ringing one (round 19, OPH-278)

`ringingAlarm` had no lower bound: any urgent alarm whose instant had passed
counted as ringing, forever. Open the app on Friday and Tuesday's alarm seized
the screen and sounded the bed — which is half of round 19's report, and it made
a device whose alarms had *stopped working* look like they finally had.

The ring window is derived from the user's own chain rather than fixed:
`max(15 min, last slot + 5 min)`. An `insistent` profile re-alerts up to 40
minutes out, and a flat window would have declared an alarm missed while the OS
was still ringing it. It is overridable
(`alliswell_alarm_stale_window`).

Older than that, the alarm appears on Home as a **missed alarm** card and opens
the ring screen in a silent mode: no sound, no haptics, no pulse, dismissible,
and it says how long ago instead of announcing itself as now. The buttons are
the same, because Tuesday's alarm still has to be acknowledged.

The card looks back **24 hours** — a bound a test found rather than one that was
reasoned out. Without it, an urgent task overdue since March showed a "missed
alarm" card forever; `tasks_flow_test` caught it as a duplicated title on Home.
The card answers "did I sleep through something?"; "what is overdue?" is a
different question the task list already answers.

## 2g. When the permission prompts open (OPH-500, ADR-0074)

iOS asks once in the life of an install, so the question waits until the person has something
to be reminded of. `NotificationScheduler.start` only initialises the gateway (taps and the
cold-start queue need that, a permission does not) and reads the AlarmKit grant.

| Situation | What happens |
| --- | --- |
| The plan is empty | Nothing is asked. No Home banner; Settings says "not asked yet" and a tap asks. |
| A plan pass first holds an alarm that can still ring | That pass asks — notifications (Android: then "Alarms & reminders"), then AlarmKit — and waits for the notification answer only. |
| The AlarmKit prompt is still open | Everything stands on the notification lane, urgent alarms with their whole chain. A yes re-plans at once: AlarmKit takes the urgent ones, then their chain is cancelled. |
| An account that already has alarms | The same rule: asked at start, as soon as the replica (or its first pull) holds one. |
| A device in a team (the replica has a roster) | Asked at start without an alarm: the extension notifies it anyway. |
| The test alarm in Settings | Counts as an alarm: it asks first. |
| An alarm is ringing, or the app is not on screen | The question waits: for the ringing alarm to be answered or to go stale, for the return to the foreground. |
| Refused | The pass goes on with what is left (Android schedules, iOS refuses and the log says so); the banner and the Settings row warn as always. |
| The app is killed under an open prompt | Not answered: the next launch asks again. |

- **Once per app run.** `AlarmPermissionPrompts` is shared by every scheduler of the run and by
  Settings. A scheduler rebuilt under an open prompt waits for the same notification answer,
  and does the AlarmKit move itself.
- **"Not asked" is remembered, not probed.** No plugin tells `notDetermined` from `denied`, so
  the gateway writes `alliswell_notifications_asked` after an answer, and the prompts write
  `alliswell_alarmkit_asked`. Installs from before this have neither key: with an alarm they are
  asked again at start (the OS answers at once, silently), and a refusal warns from then on.
- **Web.** Chrome shows its prompt at the first alarm; Safari and Firefox only from inside a tap,
  so there the ask passes unseen and the Home strip's "Allow" button is that tap.
  A browser that already allowed us and lost its subscription is subscribed again at start, alarm
  or not: that opens no prompt.
- A background turn (`applyOnce`) never asks.

## 2h. Where a tap goes (OPH-503)

| Tapped | Opens |
| --- | --- |
| A notification of one task | `/tasks/<id>` |
| A group of several tasks (one urgent minute, or a grouped fallback) | Home, which lists them — not the first task of the group |
| The server's visible push | The task in its `taskId`; Home when the id is missing or not a ULID |

The push says which row, never what it holds (I-13), and what comes back from a provider is
untrusted like a URL: only a real id becomes a route. `pushTapsProvider` (watched by the app
root) reads `onMessageOpenedApp` and `getInitialMessage`, counts a message once even when both
report it, and feeds the local gateway's queue. The queue waits for a signed-in shell, so a
phone launched by the tap while signed out opens the task after the sign-in. Android and Apple
only: a browser's click comes from the service worker.

## 3. Other platforms

**This table is generated** (OPH-317). It is rendered from
`apps/app/lib/src/notifications/platform_matrix.dart` — the same declaration
`AwPushMessaging` obeys before it asks the plugin for a token — and
`npm run check:notify-matrix` fails the build when the two disagree. §3 once
described a web permission flow that no line of code performed, for months;
that was issue #16, and this is what stops the next one.

<!-- notify-matrix:begin -->

<!-- Generated by `npm run check:notify-matrix -- --write` from
     apps/app/lib/src/notifications/platform_matrix.dart. Edit the Dart, not this. -->

| Platform | Gateway | Schedules locally | AlarmKit | Server push | In-app ring screen |
| -------- | ------- | ----------------- | -------- | ----------- | ------------------ |
| android | local | ✅ | — | fcm | ✅ |
| ios | local | ✅ | ✅ | fcm | ✅ |
| macos | local | ✅ | — | fcm | ✅ |
| windows | local | ✅ | — | — | ✅ |
| linux | local | ✅ | — | — | ✅ |
| web | web | — | — | webpush | ✅ |

<!-- notify-matrix:end -->

The prose below says what a column cannot:

- **iOS widget**: self-fetch with a read-only widget token (Epic 37, #50;
  [ADR-0070](adr/0070-widget-token.md), [ADR-0071](adr/0071-shared-keychain-group-after-first-unlock.md),
  [WIDGETS.md §3.2](WIDGETS.md#32-widget-self-fetch-contract-ios-50)). It is not a
  push and not a background mode: when WidgetKit reloads the extension, the extension asks
  `GET /widget/snapshot` itself, so a swiped-away app's widget shows a change made elsewhere
  within one reload (typically 15–60 min, no minute guarantee). WidgetKit push and iOS
  background sync stay off (ADR-0038 §8); Android's widget keeps its data-message wake, the
  macOS widget its foreground writes.
- **macOS**: same UserNotifications framework as iOS (time-sensitive
  available); flutter_local_notifications supports it. The urgent caf is not
  bundled in the macOS Runner yet — macOS stays on the default sound (a
  named-but-missing sound file would mean NO sound).
- **Windows/Linux**: no exact-wake guarantees to a closed app. The
  running app is its own alarm: the sync engine already ticks — an in-app
  alarm overlay + OS toast (best effort) fire from a foreground timer wheel.
  **Shipped 2026-07-19 (OPH-143):** the in-app overlay is `AlarmRingScreen`,
  driven by `AlarmOverlayController` (watches the replica's alarm feed + a
  foreground timer wheel armed to the next urgent fire). It is the ONLY alarm
  surface on desktop/web, and the foreground companion to the OS notification on
  mobile. Insistence is a seam (`AlarmFeedback`): **shipped 2026-07-28
  (OPH-180)** as a looping audio bed + haptic pulse. The bed is the bundled 28 s
  asset played through `audioplayers` with the iOS `AVAudioSession` category
  `.playback` — audible with the mute switch ON **while the app is in the
  foreground**, which is legitimate exactly there and is NOT the background
  audio-session trick §2b rejects — and Android `USAGE_ALARM` attributes. When a
  platform refuses to play (a browser's autoplay policy), the ring screen SAYS
  so and offers a manual "start the sound": a silent alarm that looks like it is
  ringing is the one outcome this section forbids. An `AlarmDegradationBanner` on Home surfaces the "never fail silently"
  rule for every `AlarmProblem` (DESIGN A4); a closed strip comes back after 7 days, and the
  Settings row keeps naming the problem meanwhile. On the web, a 404 from `/push/public-key`
  is `webPushUnconfigured` — the server's admin, not the person, has something to fix
  (OPH-393).
- **Windows (release zip, OPH-370)**: the plugin needs its own Windows settings
  (app name, AUMID `BubiApps.AllisWell.Desktop`, a fixed activation GUID) — without
  them every local reminder failed to initialise. The zip is unpackaged (no MSIX
  identity): scheduled toasts are still cancelled on reschedule/complete, but a
  toast already shown is not removed from Action Center.
- **Web**: the running tab is its own alarm exactly as above, and for a tab
  that is NOT running the server sends the notification at fire time
  (§0's amendment, ADR-0038 §3). Notification permission is asked for
  explicitly (OPH-313; when: §2g) and the gateway says so when it is missing, when the
  server has no VAPID key, or when the subscription was revoked — three
  states in which nothing would arrive, and none of which may fail silently.
  A push carries identifiers only; the service worker reads the words from the
  cache the app wrote (OPH-314), so a browser is the one platform where the
  server is the clock and STILL never sees the text it rings about.

## 4. Implementation plan (OPH-061…064) — SHIPPED 2026-07-15

> Status: everything below is implemented (`apps/app/lib/src/notifications/`,
> sync-push `snoozedUntil` + `reminder` acknowledge, REST acknowledge). v1
> deviations: notification actions run through the main isolate
> (`showsUserInterface: true` — a background-isolate outbox writer is future
> work). **Round 15 (OPH-234): the iOS half of that deviation was missing** —
> Darwin actions were `.plain` with no options, so iOS handled the press
> WITHOUT launching the app and the plugin routed it to the background handler
> this app deliberately does not register: Snooze/Complete on a real iPhone
> computed nothing (and could crash a dead process via the plugin's background
> dispatch). Every Darwin action now carries
> `DarwinNotificationActionOption.foreground` — the exact iOS twin of
> Android's `showsUserInterface: true`; the OPH-214 pending-queue already
> covers the cold-start delivery it produces. Offline `tomorrow_morning` uses
> the device's wall clock (the server
> computes task-timezone mornings for REST snoozes). Exact-delivery behavior
> requires the device verification pass (now OPH-140).
>
> **Round-6 additions (SHIPPED 2026-07-18, OPH-138/139):**
> - **Urgent tasks alarm at their deadline**: `effectiveRemindAt(task)` =
>   `remind_at ?? (is_urgent ? due_at : null)` in the server's
>   `reconcileTaskReminder` (one seam: REST + sync push + calendar job), and
>   the app synthesizes the same alarm from the task row until the reminder
>   row syncs down (`ReminderStore.watchAlarms`; a task with ANY row never
>   synthesizes, so acknowledged alarms stay acknowledged).
> - **Loudness model**: §1 v2 channel + §2 sound/critical gating as revised
>   above; Settings gained an honest "Urgent alarms" permission-status row.
> - Notification bodies/actions/channel names are localized (en+tr).

1. **OPH-061** — `NotificationScheduler` (Dart): watches the replica's
   `reminders` stream, diffs desired vs. scheduled (plugin `pendingNotificationRequests`),
   schedules via `zonedSchedule` in the task's timezone (`timezone` package,
   DST-safe like the server's `src/lib/time.js`), windowed to ≤40 on iOS.
   Modes: urgent → `alarmClock` + `timeSensitive`; normal →
   `exactAllowWhileIdle` + `.active`. Permission flows + degradation banners.
2. **OPH-062** — notification actions (complete / snooze presets) call the
   local store (offline-safe: they are ordinary outbox writes) —
   `POST /tasks/:id/snooze` semantics already exist server-side.
3. **OPH-063** — urgent chain + acknowledge: chain scheduling above,
   `reminders.acknowledged_at` endpoint wiring, ring-screen (full-screen
   intent where granted).
4. **OPH-064** — privacy mode: a per-device setting renders titles vs.
   "1 reminder" in notification content; server push payloads (when they
   arrive) stay IDs-only regardless (§8.3).

Verification note: exact-delivery behavior (Doze, alarm-clock icon,
time-sensitive banners) can only be proven on devices/emulators — plan a
device pass; unit tests cover the scheduler diffing and window logic.

## 5. What the user owns: instants, chain, silence (round 9 — OPH-175…179)

**(a) A task can have TWO alarm instants, and they are independent.** Until
round 9 the model was `effectiveRemindAt = remind_at ?? (urgent ? due_at : null)`
— one instant, with the reminder *replacing* the deadline. The user's rule is
different and better: _"velevki hatırlatıcı kurdum — tam görev saatinde de alarm
gibi çalmalı."_ So `alarmInstantsFor(task)` returns up to two, each its own
reminder row (`reminders.kind` ∈ `remind` | `due`):

| kind | when it exists | body |
| ---- | -------------- | ---- |
| `remind` | `remind_at` is set (any priority) | `notif.urgentFirst` / `notif.urgentRepeat` / `notif.afterSnooze` |
| `due` | `is_urgent` **and** `due_at` is set — **even when a reminder exists** | `notif.dueNow` ("Görev saati geldi") |

Identical instants collapse to one row (never ring twice for one moment). A
muted task returns none. One seam still serves REST, sync push and the calendar
job — `reconcileTaskReminder` simply loops over kinds, each row keeping its own
revision and its own "remind moved → re-arm" rule.

**(b) The chain is a device-local profile, and its OS cost is visible.**
`ReminderProfile.slots` (minutes after the instant) replaces the
`kUrgentChainOffsets` constant: sorted, deduplicated, **≥ 1 minute apart** (the
user's own anti-collision rule — sub-minute steps are refused with a reason),
first slot ≥ 0, at most **20**. Post-snooze re-rings run the same profile from
`snoozed_until` and are labelled as a snooze round, not as a first alert.

The cap arithmetic that the settings screen must show, because the OS enforces
it silently: iOS keeps the **64 soonest pending** local notifications, we window
at 40, so

> `alarms_fully_covered ≈ floor(40 / slots_per_alarm)`

— a 5-slot profile covers 8 concurrent alarms, a 20-slot profile covers 2. Beyond
that the window drops the farthest slots (they re-fill as time passes, on every
foreground/sync). AlarmKit does not multiply: one alarm = one entry, ring-until-
answered is native — another reason §2b is the better lane.

**(c) Silence is a state.** `tasks.alarms_muted_at` (null = live) makes
"süresiz ertele" a real, syncing, reversible fact: instants become empty →
`reconcileTaskReminder` cancels the rows → every device's chain dies. The task
stays **open**; muting is not completing, and the UI keeps saying the alarm is
off (DESIGN §11 A5). Un-muting re-arms through the ordinary create path, and if
the instant is already in the past the app says so instead of pretending.

## 6. Diagnostics: the alarm log (round 9 — OPH-176)

Round 9 cost a whole evening to a question we could not answer — *which* lane
fired, with *which* sound, at *which* slot. From now on the device keeps a local
ring buffer (`alarm_events`, ~200 rows, never synced): instant, lane
(`notification` | `alarmkit` | `inapp`), kind, slot index, urgent flag, sound
name, interruption level, task/reminder id, and the event
(`scheduled` | `cancelled` | `interacted` | `action` | `ring_shown` |
`degraded` — the last one written when the permission probe says delivery is
limited).

**Shipped 2026-07-28 (OPH-176).** `alarm_events` (drift v9) + `AlarmLog`, written
by the scheduler (both lanes), the notification action router, the in-app ring
screen and the permission probe; read by Settings → "Alarm günlüğü" (read-only,
scope sentence ABOVE the data, copy-to-clipboard). Two rules the implementation
enforces: the **loudness decision is one pure function** (`awDeliveryFor`) whose
result the gateway both applies and reports, so the log records what was actually
asked for; and **the log can never break what it observes** — every write is
guarded and fire-and-forget (during the work an unguarded write made the probe
fail on a surface with no database, and a device with alarms OFF briefly looked
healthy — precisely the lie this section exists to prevent).

Honest scope, stated in the UI: **iOS gives no callback for a notification the
user never touches**, so the log proves what we SCHEDULED, what the user
INTERACTED with, and what rang IN-APP — it must never claim "delivered". That is
still enough to settle every round-9 question (was the slot scheduled? which
sound name? which lane? was it cancelled early?).

## References

1. Android — Schedule alarms (exact vs. inexact, Doze behavior, best practices):
   <https://developer.android.com/develop/background-work/services/alarms>
2. Android 14 behavior change — `SCHEDULE_EXACT_ALARM` denied by default (+
   `USE_EXACT_ALARM` policy):
   <https://developer.android.com/about/versions/14/changes/schedule-exact-alarms>
3. `AlarmManager` API reference (`setExactAndAllowWhileIdle`, `setAlarmClock`):
   <https://developer.android.com/reference/android/app/AlarmManager>
4. Optimize for Doze and App Standby (allow-while-idle ~9-minute rate limit):
   <https://developer.android.com/training/monitoring-device-state/doze-standby>
5. Full-screen intent limits on Android 14+ (AOSP) and the Play policy
   declaration: <https://source.android.com/docs/core/permissions/fsi-limits>,
   <https://support.google.com/googleplay/android-developer/answer/13392821>
6. Android 14 behavior changes overview (FSI special access,
   `canUseFullScreenIntent`):
   <https://developer.android.com/about/versions/14/behavior-changes-14>
7. Apple — Scheduling a notification locally from your app:
   <https://developer.apple.com/documentation/usernotifications/scheduling-a-notification-locally-from-your-app>
8. Apple archive — local notification limits (64 soonest kept):
   <https://developer.apple.com/library/archive/documentation/NetworkingInternet/Conceptual/RemoteNotificationsPG/SchedulingandHandlingLocalNotifications.html>
9. flutter_local_notifications — `zonedSchedule`, `AndroidScheduleMode`
   (`exactAllowWhileIdle`, `alarmClock`), permission APIs:
   <https://pub.dev/packages/flutter_local_notifications>
10. Apple — `UNNotificationInterruptionLevel` (passive/active/timeSensitive/critical)
    + WWDC21 "Send communication and Time Sensitive notifications":
    <https://developer.apple.com/documentation/usernotifications/unnotificationinterruptionlevel>,
    <https://developer.apple.com/videos/play/wwdc2021/10091/>
11. Apple — Critical Alerts entitlement:
    <https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.usernotifications.critical-alerts>
12. Android — notification channels are immutable after creation:
    <https://developer.android.com/develop/ui/views/notifications/channels>
13. AOSP — DND classifies alarms by category/audio usage
    (`ZenModeFiltering.java`):
    <https://github.com/aosp-mirror/platform_frameworks_base/blob/main/services/core/java/com/android/server/notification/ZenModeFiltering.java>
14. Apple — `UNNotificationSound` (formats, 30 s cap, critical volume):
    <https://developer.apple.com/documentation/usernotifications/unnotificationsound>
15. Critical-alerts request form (Account Holder sign-in):
    <https://developer.apple.com/contact/request/notifications-critical-alerts-entitlement/>;
    rejection precedent for alarm-clock use:
    <https://developer.apple.com/forums/thread/690030>
16. Apple — AlarmKit (iOS 26+, WWDC25 session 230 "Wake up to the AlarmKit
    API"): <https://developer.apple.com/documentation/alarmkit>,
    <https://developer.apple.com/videos/play/wwdc2025/230/>,
    <https://developer.apple.com/documentation/AlarmKit/scheduling-an-alarm-with-alarmkit>
17. AlarmKit in practice (round 9 research, 2026-07-27) — widget-extension /
    `ActivityConfiguration` + `NSSupportsLiveActivities` requirement, custom
    `AlertConfiguration.AlertSound.named`, Apple Watch/Standby reach:
    WWDC25-230 notes <https://wwdcnotes.com/documentation/wwdc25-230-wake-up-to-the-alarmkit-api/>,
    countdown-timer walkthrough <https://nilcoalescing.com/blog/CountdownTimerWithAlarmKit/>,
    custom-sound threads <https://developer.apple.com/forums/thread/788836>,
    <https://developer.apple.com/forums/thread/795417>
18. Apple — `UNNotificationSound` name resolution order (app container
    `Library/Sounds` → app group container → bundle) and the ≤30 s / aiff-wav-caf
    format rules; the silent fall-back to the default sound when a name does not
    resolve: <https://developer.apple.com/documentation/usernotifications/unnotificationsound>,
    <https://developer.apple.com/forums/thread/49512>
19. Apple — Apple Watch alert routing the user controls (Watch app → Sounds &
    Haptics, "Prominent" haptic, watchOS 26 ambient volume) and notification
    forwarding while the iPhone is locked:
    <https://support.apple.com/guide/watch/choose-alert-sounds-and-haptics-apd58cffe6a4/watchos>,
    <https://support.apple.com/en-us/108274>
