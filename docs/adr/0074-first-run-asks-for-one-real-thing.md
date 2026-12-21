# ADR-0074 — First run: one real item first, the permission with the first alarm

- **Status:** Accepted
- **Date:** 2026-12-22
- **Related task:** OPH-500 (the permission), OPH-501 (the empty Home)
- **Related:** [ADR-0015](0015-alarm-delivery-and-reminder-profiles.md) (what the permissions are
  for), DESIGN §50 (the rules on screen), BLUEPRINT §12.7 (deviation, below)

## Context

A new account opened on two requests before it held anything. The shell asked for notifications,
then for AlarmKit, the moment it appeared: iOS never shows that prompt twice, so a "no" given
before there was anything to be reminded of cost every later alarm. And the empty Home had one
button that put a cursor into an empty field, which left the person to invent the first task, and
said nothing about alarms or notes, two of the three things the app is for.

The owner approved (2026-12-22) a first run that leads to something real, and kept the tour as it
is. Out of bounds for the whole epic: a full-screen welcome, sample content seeded without a tap,
scores, streaks, and any answer collected about the person.

## Decision

1. **The empty Home asks one question: what should we add first?** Three equal choices, each
   opening the surface that already creates that thing:
   - **Task** focuses the quick-add field and fills it with an example the offline parser reads.
     Text the person already typed is never replaced.
   - **Alarm** opens the new-task form with the urgent alarm on, due at the whole minute two after
     now, whatever day the calendar has selected: close enough to be heard while they still look.
   - **Note** opens an empty note editor.
2. **A choice saves nothing.** The item exists when the person saves it. The choice is not stored,
   synced or sent, and there is no "skip": the quick-add field stays above, and using it, or
   anything else, is skipping. The face returns until the first task exists.
3. **A choice is offered only to somebody who may finish it:** Task needs `tasks.create`; Alarm
   needs that and `alarms.create_urgent`, because an alarm that may not be armed never rings; Note
   needs `notes.create`. With none, Home states that it is empty and asks nothing.
4. **The notification permission is asked for when the first alarm is set**, not when the app
   opens: notifications first, AlarmKit after, at most once per app run. An account that already
   has alarms is asked at start, once its first pull has landed. "Not asked yet" is not a fault:
   no Home banner, a neutral line in Settings with a way to grant it. A refusal warns as before.
5. **The tour does not change** (owner decision 2026-12-22): four steps, started by itself on the
   first Home, replayable from Settings, DESIGN §50 F1, F2 and F4.

**Deviation from BLUEPRINT §12.7.** It describes a welcome card and a tour of the navigation items
that explains what each section is. The tour has been four things to do since OPH-404, with no
welcome card; this ADR records that and adds that the way into a first item is the empty Home, not
a step of the tour. §12.7's once-per-device start, "Skip" and replay from Settings still hold.

## Alternatives considered

- **A welcome screen or a set-up questionnaire.** Puts a wall in front of an empty app, and its
  answers would have to be kept somewhere.
- **Seeding sample tasks.** Fills the list with work that is not the person's, to be deleted by
  them, and syncs it to every device.
- **Creating the item on the tap** (an alarm in two minutes, no form). Faster, but it writes
  something nobody named; the form shows the title, the time and the alarm switch before Add.
- **Asking for the permission with an explanation screen at start.** Still asks before there is a
  reason. The first alarm is the reason.

## Consequences

- The first alarm rings minutes after sign-up, in front of the person, and the permission prompt
  arrives with it. The new-task form no longer derives a reminder an hour before the deadline when
  that moment has passed; it would have been saved as a missed alarm. Quick add still does.
- Somebody who only writes notes is still asked: "first run" is an account with no task.
- One callback (`HomeScreen._onFirstItem`) hears every choice, so a content-free count of the
  three (OPH-508) needs no second place.
