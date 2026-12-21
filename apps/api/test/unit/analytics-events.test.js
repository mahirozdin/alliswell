import { describe, it, expect } from 'vitest';
import {
  FORBIDDEN,
  declaredEvents,
  problemsIn,
  readApp,
  readAllowlist,
} from '../../../../scripts/analytics/events.mjs';

/**
 * OPH-508 — the gate that keeps docs/PRIVACY.md true: what the app may tell
 * Analytics is a list a person agreed to, and everything else goes red.
 */
const PLUGIN = 'core/firebase/firebase_bootstrap.dart';
const EVENTS = 'core/firebase/usage_stats.dart';

describe('check:analytics-events (OPH-508)', () => {
  const files = readApp();
  const allowed = readAllowlist();
  const inject = (file, text) => new Map(files).set(file, `${files.get(file) ?? ''}\n${text}\n`);

  it('the app as it is passes, and the list is exactly the four events', () => {
    expect(problemsIn(files, allowed)).toEqual([]);
    expect(allowed).toEqual([
      'first_item_created.kind=alarm',
      'first_item_created.kind=note',
      'first_item_created.kind=task',
      'first_run_choice.kind=alarm',
      'first_run_choice.kind=note',
      'first_run_choice.kind=task',
      'notif_permission.result=denied',
      'notif_permission.result=granted',
      'today_done',
    ]);
  });

  it.each([
    ['a new event', "todayDone('today_done', null, {}),\n  opened('app_opened', null, {})"],
    ['a new value', "todayDone('today_done', 'count', {'1', 'many'})"],
    ['a value that is not a literal', "todayDone('today_done', 'title', {kTitle})"],
  ])('%s in the enum is red', (_, entry) => {
    const text = files.get(EVENTS).replace("todayDone('today_done', null, {})", entry);
    expect(text).not.toBe(files.get(EVENTS));
    expect(problemsIn(new Map(files).set(EVENTS, text), allowed)).not.toEqual([]);
  });

  it('an allowed line the app no longer sends is red too', () => {
    expect(problemsIn(files, [...allowed, 'gone.kind=x'])).toHaveLength(1);
  });

  it.each(FORBIDDEN.map(({ name, example }) => [name, example]))(
    '%s is red wherever it is written, even in the plugin file',
    (_, example) => {
      expect(problemsIn(inject(PLUGIN, example), allowed)).not.toEqual([]);
      expect(problemsIn(inject('router.dart', example), allowed)).not.toEqual([]);
    },
  );

  it('the plugin is reachable from one file, and sends from one line', () => {
    const plugin = "import 'package:firebase_analytics/firebase_analytics.dart';";
    expect(problemsIn(inject('router.dart', plugin), allowed)).toHaveLength(1);
    expect(problemsIn(inject('router.dart', "a.logEvent(name: 'x');"), allowed)).toHaveLength(1);
    expect(problemsIn(inject(PLUGIN, "a.logEvent(name: 'x');"), allowed)).toHaveLength(1);
    expect(problemsIn(inject(PLUGIN, "a.logLogin(loginMethod: 'x');"), allowed)).toHaveLength(1);
    expect(problemsIn(inject(EVENTS, "_analytics.logEvent('x', null);"), allowed)).toHaveLength(1);
  });

  it('a mention in a comment is not a call', () => {
    expect(problemsIn(inject('router.dart', '// never setUserId(…)'), allowed)).toEqual([]);
  });

  it('an enum it cannot read is red, not empty', () => {
    expect(() => declaredEvents('enum Other { a }')).toThrow();
  });
});
