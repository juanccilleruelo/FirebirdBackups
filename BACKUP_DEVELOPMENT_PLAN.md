# Firebird backup development plan

## Scope and principles

FirebirdBackups will orchestrate the official Firebird utilities `gbak` and
`nbackup`; it will never copy an active `.fdb` file directly. Scheduled work
can run as a Windows service or while the desktop application is running.
Windows Task Scheduler integration remains out of scope.

All automatic and manual executions will use one execution engine. Credentials
must not appear in commands, logs, history or error messages.

## Phase 1: Backup policy model

For each registered database, store:

- Enabled state and descriptive name.
- Firebird installation and utility locations, auto-detected with optional
  explicit overrides in the application settings.
- Connection target and secret reference.
- Backup destination.
- Independent schedules for physical full backups, physical incrementals and
  logical `gbak` backups.
- Retention configuration.
- Restore-verification configuration.

Initial default policy:

- One periodic `nbackup` full backup, proposed weekly.
- One `nbackup` incremental backup each day.
- Retain two complete physical backup chains; make this count configurable.
- One independent `gbak` logical copy, weekly or monthly, with its own
  activation, destination and retention; retain four copies by default.

## Phase 2: Startup environment checks

At application startup, and when a profile is configured, diagnose:

- Presence, executability and version of `gbak`, `nbackup` and `isql`.
- Presence and running state of a local Firebird Server installation.
- Availability, write access and free space of the backup destination.
- Validity of each profile's paths and configuration.

An invalid profile is visible in the interface and cannot start a backup. The
diagnostic reports the failed prerequisite and a safe corrective action.

## Phase 3: Internal scheduling

Implement a scheduler that evaluates enabled policies while the Windows service
or the desktop application is running.

- Record a scheduled run as missed if the application was not running when it
  was due.
- Do not silently present a missed run as completed.
- Defer the policy for recovering missed runs until a later product decision.
- Use the Windows service when enabled; the desktop application runs a local
  scheduler otherwise.

## Phase 4: Single execution engine

Create one engine used by scheduled runs, **Run now**, restore verification and
future script integration.

- Build `gbak` and `nbackup` arguments from typed settings; do not invoke a
  command shell.
- Start tools as child processes and keep stdout and stderr separate.
- Record a sanitized execution snapshot: selected policy revision, operation,
  timestamps, exit code, duration, output paths, size, outcome and diagnostics.
- Prevent concurrent operations on the same database.
- Support correct cancellation and retain clear recovery guidance for an
  interrupted `nbackup` operation.

Outcome states are: successful, warning, failed, cancelled and interrupted.

## Phase 5: Physical-chain retention

Retention is chain-aware:

- An `nbackup` full backup and all of its incrementals are one chain.
- Never delete a full backup while a retained incremental depends on it.
- After a successful new full backup, retain the configured number of newest
  complete chains. With the default of two, delete the third and older chains.
- Delete a retired chain's full backup, incrementals and non-secret manifest
  together.
- Run cleanup only after a successful backup. Requiring a successful
  verification before retention was evaluated and discarded for this stage.
- When a retention change is more restrictive, show the affected chains or
  copies and require explicit confirmation before applying cleanup.

## Phase 6: Manual execution and user feedback

Provide **Run now** for each profile. It uses the same engine and safeguards as
scheduled execution.

The interface must show current activity, last success, next scheduled run,
last verification, destination size and actionable error details without
exposing secrets.

## Phase 7: Restore verification and health checks

At a configurable interval, restore a selected backup or complete chain to a
unique non-production temporary location.

Verification succeeds only when all of these steps succeed:

1. The official restore operation (`gbak` or `nbackup`) exits successfully.
2. The restored database can be opened by a non-production local Firebird
   endpoint.
3. A minimal connectivity query, such as `SELECT 1 FROM RDB$DATABASE`, works.
4. Basic metadata can be read.
Record the result and sanitized diagnostics. Remove only the uniquely created
temporary restore location after recording the result.

## Phase 8: Future script interface

Discarded by product decision for this project.

## Phase 9: Manual test plan

The project uses manual tests over disposable databases and temporary
destinations; an automated suite is not part of this stage.

Use disposable databases and temporary destinations to test:

- Argument construction and secret redaction.
- Full and incremental `nbackup` chains.
- Retention with two retained full chains and configurable counts.
- `gbak` backup and restore paths.
- Missing utilities, stopped Firebird Server, insufficient space and unavailable
  destinations.
- Conflicting runs, cancellation and interruption recovery.
- Restore verification, failed health checks and temporary-location cleanup.
- Accurate reporting of missed scheduled runs.

## Phase 10: Windows service

The service mode is disabled by default and controlled from the application
settings. Existing databases created with the previous default are migrated
once to disabled.

- The same executable runs as `FirebirdBackupsService` with the `-service`
  switch. Installation and removal use elevated helper modes of the same
  executable.
- The service runs as `LocalSystem` and executes the scheduler and restore
  verification on its own thread. The desktop application detects the running
  service and does not start a second scheduler.
- Firebird credentials are mirrored to DPAPI machine-encrypted files with
  restricted ACLs next to the executable, because the service account cannot
  read the interactive user's Windows Credential Manager.
- The service logs activity and errors to the shared SQLite database. Windows
  tray notifications remain a desktop-only feature.
- Per-database file locks prevent the service and the desktop application from
  running copy or restore operations on the same database simultaneously.

## Phase 11: Interface language

- At startup, the desktop application detects the Windows user interface
  language. A Spanish variant uses Spanish for all form, dialog, notification,
  and activity-log texts; any other language uses English.
- The source language of the code and UI strings is English. Spanish is
  applied as a translation.
- The service engine writes the activity-log messages in English. The desktop
  application translates them to Spanish when needed and translates legacy
  Spanish entries to English.

## Decisions pending

- Recovery policy for missed runs after the app has been closed.
