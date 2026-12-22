#!/usr/bin/env node
/**
 * OPH-508 — what the app tells Analytics is a list a person agreed to.
 *
 * `docs/PRIVACY.md` names every event the official builds send and says no
 * account id goes with them. Before this gate the policy and the code had
 * drifted apart for months. Two sides, like `scripts/push/payload.mjs`:
 *
 *   POLICY  scripts/analytics/allowed-events.txt   event, or event.parameter=value
 *   CODE    the UsageEvent enum in core/firebase/usage_stats.dart
 *
 * and a second question that does not depend on either: is there any OTHER way
 * out? Only the plugin file may import `firebase_analytics`, an event leaves
 * through one line of it, that line forwards the UsageEvent's own name and its
 * agreed value and nothing else (FORWARDS), and what would name a person, a
 * device or a screen (a route holds ids) may not be written anywhere.
 *
 *   node scripts/analytics/events.mjs           # check (CI)
 *   node scripts/analytics/events.mjs --write   # accept a deliberate change
 *
 * A new line in the list is a new sentence in PRIVACY.md and PRIVACY.tr.md.
 */
import { readFileSync, readdirSync, writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { dirname, join, relative, resolve, sep } from "node:path";

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), "../..");
const LIB = resolve(ROOT, "apps/app/lib");
const ALLOWLIST = resolve(ROOT, "scripts/analytics/allowed-events.txt");

const PLUGIN_FILE = "core/firebase/firebase_bootstrap.dart";
const EVENTS_FILE = "core/firebase/usage_stats.dart";

/** Never, in any file: each would put a person, a device or a route into a report. */
export const FORBIDDEN = [
  { name: "setUserId", example: "analytics.setUserId(id: 'x');" },
  { name: "setUserIdentifier", example: "crashlytics.setUserIdentifier('x');" },
  {
    name: "setUserProperty",
    example: "analytics.setUserProperty(name: 'a', value: 'b');",
  },
  {
    name: "setDefaultEventParameters",
    example: "analytics.setDefaultEventParameters({'a': 1});",
  },
  { name: "setCustomKey", example: "crashlytics.setCustomKey('a', 'b');" },
  {
    name: "logScreenView",
    example: "analytics.logScreenView(screenName: '/tasks/1');",
  },
  {
    name: "FirebaseAnalyticsObserver",
    example: "FirebaseAnalyticsObserver(analytics: a);",
  },
];

/**
 * The one way an event leaves, word for word: in the enum's file up to and
 * including the call, in the plugin file the call it lands on. Compared without
 * comments, whitespace and trailing commas. A deliberate change is made here
 * too, by somebody who has looked at what it sends.
 */
const FORWARDS = {
  [EVENTS_FILE]: `
    Future<void> _send(UsageEvent event, [String? value]) async {
      if (!_enabled) return;
      final parameter = event.parameter;
      if (parameter == null ? value != null : !event.allowed.contains(value)) {
        return;
      }
      try {
        await _analytics.logEvent(
          event.eventName,
          parameter == null ? null : {parameter: value!},
        );`,
  [PLUGIN_FILE]: `
    Future<void> logEvent(String name, Map<String, Object>? parameters) =>
        _analytics.logEvent(name: name, parameters: parameters);`,
};

const squash = (text) => text.replace(/\s+/g, "").replace(/,([)}\]])/g, "$1");

/** Every Dart file of the app, by its path under lib/src (or lib/). */
export function readApp(root = LIB) {
  const files = new Map();
  for (const entry of readdirSync(root, {
    recursive: true,
    withFileTypes: true,
  })) {
    if (!entry.isFile() || !entry.name.endsWith(".dart")) continue;
    const path = join(entry.parentPath, entry.name);
    const name = relative(root, path)
      .split(sep)
      .join("/")
      .replace(/^src\//, "");
    files.set(name, readFileSync(path, "utf8"));
  }
  return files;
}

export const readAllowlist = () =>
  readFileSync(ALLOWLIST, "utf8").split("\n").filter(Boolean);

/** The code without its whole-line comments, which may name what is forbidden. */
const code = (text) =>
  text
    .split("\n")
    .filter((line) => !/^\s*\/\//.test(line))
    .join("\n");

/**
 * The enum as sorted lines. Anything it cannot read as string literals throws:
 * a gate that skips what it does not understand is green for the wrong reason.
 */
export function declaredEvents(source) {
  const body = /enum UsageEvent \{([\s\S]*?);\s*\n\s*const UsageEvent\(/.exec(
    code(source),
  )?.[1];
  if (!body)
    throw new Error(`the UsageEvent enum was not found in ${EVENTS_FILE}`);
  const entry =
    /^\s*\w+\(\s*'(\w+)',\s*(?:'(\w+)'|null),\s*\{([^}]*)\},?\s*\)\s*(?:,|$)/;
  const lines = [];
  let rest = body;
  while (rest.trim()) {
    const match = entry.exec(rest);
    if (!match)
      throw new Error(
        `not a plain UsageEvent entry: ${rest.trim().split("\n")[0]}`,
      );
    const [whole, event, parameter, list] = match;
    const values = list
      .split(",")
      .map((v) => v.trim())
      .filter(Boolean);
    if (values.some((v) => !/^'\w+'$/.test(v))) {
      throw new Error(
        `${event}: every value must be a plain word in quotes, got {${list}}`,
      );
    }
    if (Boolean(parameter) !== values.length > 0) {
      throw new Error(`${event}: a parameter and its values come together`);
    }
    if (parameter)
      lines.push(
        ...values.map((v) => `${event}.${parameter}=${v.slice(1, -1)}`),
      );
    else lines.push(event);
    rest = rest.slice(whole.length);
  }
  return lines.sort();
}

/** @returns {string[]} what is wrong; empty when the app keeps to the list. */
export function problemsIn(files, allowed) {
  const problems = [];
  try {
    const declared = declaredEvents(files.get(EVENTS_FILE) ?? "");
    for (const line of declared) {
      if (!allowed.includes(line))
        problems.push(`the app sends "${line}", which is not agreed to`);
    }
    for (const line of allowed) {
      if (!declared.includes(line))
        problems.push(`"${line}" is agreed to, but the app does not send it`);
    }
  } catch (error) {
    problems.push(error.message);
  }
  for (const [name, text] of files) {
    const source = code(text);
    for (const { name: banned } of FORBIDDEN) {
      if (new RegExp(`\\b${banned}\\b`).test(source))
        problems.push(`${name}: ${banned}`);
    }
    if (
      name !== PLUGIN_FILE &&
      source.includes("package:firebase_analytics/")
    ) {
      problems.push(
        `${name}: imports firebase_analytics; only ${PLUGIN_FILE} may`,
      );
    }
    // One line in the enum's own file (UsageStats._send) and the plugin line
    // behind it; in the plugin file the SDK's named events count as well. Any
    // mention counts, not only a call: `final send = analytics.logEvent;`.
    const send =
      name === PLUGIN_FILE ? /\.log(?:[A-Z]\w*)?\b/g : /\.logEvent\b/g;
    const sends = source.match(send) ?? [];
    const expected = name === PLUGIN_FILE || name === EVENTS_FILE ? 1 : 0;
    if (sends.length !== expected) {
      problems.push(
        `${name}: ${sends.length} event call(s), expected ${expected}`,
      );
    }
    if (name in FORWARDS && !squash(source).includes(squash(FORWARDS[name]))) {
      problems.push(
        `${name}: the event call no longer forwards only the event's own name and agreed value (FORWARDS)`,
      );
    }
  }
  return problems;
}

if (
  process.argv[1] &&
  resolve(process.argv[1]) === fileURLToPath(import.meta.url)
) {
  const files = readApp();
  if (process.argv.includes("--write")) {
    const lines = declaredEvents(files.get(EVENTS_FILE) ?? "");
    writeFileSync(ALLOWLIST, `${lines.join("\n")}\n`);
    console.log(
      `analytics events: wrote ${lines.length} lines. PRIVACY.md and PRIVACY.tr.md name them too.`,
    );
  } else {
    const problems = problemsIn(files, readAllowlist());
    if (problems.length > 0) {
      console.error(
        "✗ analytics events:\n" +
          problems.map((p) => `    ${p}`).join("\n") +
          "\n\n  docs/PRIVACY.md tells people exactly what is counted, and that no account id\n" +
          "  goes with it. A deliberate change is made in the enum, in that text (EN and TR)\n" +
          "  and in scripts/analytics/allowed-events.txt (--write).",
      );
      process.exit(1);
    }
    console.log(
      `analytics events: OK (${readAllowlist().length} agreed lines)`,
    );
  }
}
