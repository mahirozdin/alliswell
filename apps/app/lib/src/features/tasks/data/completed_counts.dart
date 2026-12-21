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
