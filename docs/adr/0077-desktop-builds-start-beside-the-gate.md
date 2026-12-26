# ADR-0077 — Desktop builds start beside the test gate

- **Status:** Accepted
- **Date:** 2026-12-26
- **Related task:** none (CI speed round, owner request)

## Context

ADR-0051 gave the `desktop` job `needs: gate`. The Windows build takes about eight minutes, so
once the gate itself is short it becomes the longest part of a release, and the README's
`releases/latest/download/<name>` links answer 404 from the moment the Release exists until
`desktop-attach` finishes.

## Decision

The `desktop` job of `release.yml` has no `needs`: it starts with the tag, beside the gate. It
only builds and uploads a workflow artifact (kept 7 days). Publishing keeps its order:
`desktop-attach` needs `release`, `release` needs `gate`, so a red gate creates no Release and
attaches nothing. The rest of ADR-0051 stands.

## Alternatives considered

- **Building the container images beside the gate too.** Their job builds and pushes in one step,
  so untested code would reach the registry. Splitting build from push moves whole images between
  jobs for about two minutes; not worth the moving parts.

## Consequences

- The desktop files are attached minutes earlier, usually right after the Release is created.
- A tag whose gate goes red has spent a Windows and a Linux build for nothing.
- An artifact of an untested build can exist on the workflow run for 7 days. It is not a release
  asset and nothing links to it.
