---
name: firebird-backup-manager
description: Design, implement, review, or operate a small Delphi application that orchestrates safe Firebird backups and verification through official gbak and nbackup tools. Use for Firebird backup scheduling, retention, restore testing, and operational alerts; not for implementing a custom backup format or general database administration.
---

# Firebird Backup Manager

Build an operationally simple, reliable backup manager for Firebird. Its value is orchestration: configuration, scheduling, invocation of official utilities, retention, evidence, notifications, and restore verification.

## Product boundary

- Invoke the Firebird utilities supplied by the registered installation; do not implement a backup-file format or attempt to replace database administration tools.
- Support logical backups and restores through `gbak`, physical full/incremental backups through `nbackup`, and a combined policy when required.
- Never copy a live `.fdb` directly. Any external file copy of an active database must use the explicitly modelled `nbackup -LOCK` / `-UNLOCK` workflow and must always attempt cleanup after an interruption.
- A guided restore always targets a new, empty location. Do not offer in-place restoration over a configured production database.
- Treat credentials as secrets: do not place them in command logs, process output, error dialogs, or plain-text configuration. Prefer OS-backed credential storage when available.

## Discovery before implementation

Confirm the supported Firebird versions and inspect the actual `gbak`/`nbackup` help from the registered tool directory. Build command arguments from structured settings, never through an interpolated shell command.

Keep the executable paths, database target or alias, connection mode, credentials reference, backup destination, strategy, schedule, retention policy, and verification policy explicit in the domain model. Validate paths, write permission, available space, tool availability, and destination reachability before a scheduled job is accepted.

## Execution model

- Start utilities as child processes without a shell; capture stdout and stderr separately, stream both to an execution record, and redact secrets before persistence or display.
- Record the immutable execution snapshot: configuration revision, requested operation, command-safe arguments, started/finished timestamps, exit code, duration, output paths, output size, result, and sanitized diagnostics.
- Define outcome states that distinguish success, warning, failed, cancelled, and interrupted. An interrupted or timed-out operation must remain visible and actionable.
- Prevent conflicting operations on the same registered database. Make cancellation graceful where possible and leave clear recovery guidance, especially around database locking.
- Design scheduling so missed runs after the app was offline are visible; do not silently pretend that they ran.

## Backup policies

- Model `gbak` logical backups, `nbackup` full backups, `nbackup` incrementals, and a combined policy separately. Enforce valid chains: an incremental requires an intact compatible full base and preceding increments.
- Make retention chain-aware. Never delete an `nbackup` base while a retained incremental depends on it. Prefer retention after a successful new backup and verification, with a dry-run preview for manual cleanup.
- Use explicit naming that includes database identity, method, backup level, timestamp, and a collision-resistant run identifier. Store a manifest/metadata record alongside the backup only when it contains no secret material.
- Treat local folders, network shares, and synchronized folders as destinations with different failure modes; perform reachability and free-space checks before writing.

## Restore verification and alerts

Schedule a verification restore independently of backup creation. Restore to a unique temporary directory, start or connect to the restored database using a non-production endpoint, perform a minimal health check, then remove only that unique temporary directory after recording the result.

Warn when free space is insufficient, a backup or verification fails, a configured database has exceeded its maximum backup age, a run times out, or an `nbackup` lock may require intervention. Notifications must include the affected database, operation, time, and safe next action without exposing credentials.

## Delphi implementation guidance

Keep UI, policy/domain logic, persistence, process execution, scheduler, and notification components separate. Use typed configuration records/classes and a repository abstraction; make process execution testable behind an interface. The first release should favour a local embedded configuration store and a single-user desktop workflow over networked multi-user complexity.

For every feature, add tests around argument construction, policy validation, chain-aware retention, state transitions, redaction, and restore-target safety. Integration tests must use disposable databases and temporary directories, never a production `.fdb`.

