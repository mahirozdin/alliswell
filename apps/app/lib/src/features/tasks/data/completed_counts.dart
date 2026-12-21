import '../../../core/day_boundary.dart';
import 'task.dart';

/// How many of [tasks] were completed in [from, to) — two local boundaries.
/// Status and stamp both decide: a cancelled or reopened task is not a
/// completed one, and one without a stamp belongs to no day.
int completedBetween(Iterable<Task> tasks, DateTime from, DateTime to) =>
    tasks.where((task) {
      final at = task.completedAt;
      return task.isCompleted &&
          at != null &&
          !at.isBefore(from) &&
          at.isBefore(to);
    }).length;

/// How many of [tasks] were completed in the week [now] is in and in the one
/// before it (OPH-505, DESIGN §20 C4).
({int thisWeek, int lastWeek}) completedWeeks(
  Iterable<Task> tasks,
  DateTime now,
) {
  final monday = awStartOfWeek(now);
  DateTime weeksOn(int weeks) =>
      DateTime(monday.year, monday.month, monday.day + 7 * weeks);
  return (
    thisWeek: completedBetween(tasks, monday, weeksOn(1)),
    lastWeek: completedBetween(tasks, weeksOn(-1), monday),
  );
}
