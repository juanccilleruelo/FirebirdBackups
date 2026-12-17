# Firebird backup development plan

## Scope and principles

FirebirdBackups will orchestrate the official Firebird utilities `gbak` and
`nbackup`; it will never copy an active `.fdb` file directly. The first
delivery is a desktop application that performs scheduled work only while it
is running. Windows Task Scheduler and a Windows service are explicitly out
of scope for this stage.

All automatic and manual executions will use one execution engine. Credentials
must not appear in commands, logs, history or error messages.

## Phase 1: Backup policy model

For each registered database, store:

- Enabled state and descriptive name.
- Firebird installation and utility locations.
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

The exact role and schedule of `gbak` logical copies remain a product decision,
but the data model and execution engine will support them from the beginning.

## Phase 2: Startup environment checks

At application startup, and when a profile is configured, diagnose:

- Presence, executability and version of `gbak` and `nbackup`.
- Presence and running state of a local Firebird Server installation.
- Availability, write access and free space of the backup destination.
- Validity of each profile's paths and configuration.

An invalid profile is visible in the interface and cannot start a backup. The
diagnostic reports the failed prerequisite and a safe corrective action.

## Phase 3: Internal scheduling

Implement an in-application scheduler that evaluates enabled policies while
FirebirdBackups is open.

- Record a scheduled run as missed if the application was not running when it
  was due.
- Do not silently present a missed run as completed.
- Defer the policy for recovering missed runs until a later product decision.
- Keep Task Scheduler and Windows Service integration for a future phase.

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
- Run cleanup only after a successful backup and, when configured, successful
  verification.
- Provide a dry-run preview before introducing automatic deletions.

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
5. Optional application-specific health queries pass when they are defined.

Record the result and sanitized diagnostics. Remove only the uniquely created
temporary restore location after recording the result.

## Phase 8: Future script interface

Prepare the execution engine for a non-interactive entry point such as:

`FirebirdBackups.exe --run-profile <profile-id>`

Do not expose this interface until its authorization model, credential handling,
arguments and result codes are explicitly designed.

## Phase 9: Test plan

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

## Decisions pending

- Exact recurrence for the default full backup.
- Exact role and cadence of logical `gbak` backups.
- Recovery policy for missed runs after the app has been closed.
- Credential storage mechanism.
- Application-specific queries that establish a restored database's health.
- Script contract and authorization model.
