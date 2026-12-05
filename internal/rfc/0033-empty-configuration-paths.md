# RFC 0033: Empty Configuration Paths

- **Status:** Draft
- **Type:** Fix
- **Created:** 2026-12-03
- **Branch:** development

## Summary

A path in the configuration that is empty or consists of white space means "not set". It no
longer becomes the project root. A command that needs such a path fails and names the option.

## Motivation

A configuration path is combined with the project root, so an empty one names the root itself.
Without `backupPath`, `Build.BackupPath` is the project root, and a build that is given this
value writes its backups into the project directory without a message. An empty `dataFile`
fails with "Failed to load release file '<project root>' because it does not exist", and
`New-PSScriptBuilderReleaseData -WhatIf` reports success for it.

## Detailed Design

1. **The rule.** A path option whose value is empty or white space only is not set: its
   property stays empty. For the optional `backupPath` a missing key and `null` mean the same.
   Only a path that is set is resolved against the project root.
2. **Where it fails.** The command that reads or writes a file checks explicitly that its path
   is set, also under `-WhatIf`, and the message names the configuration option. An empty path
   that is merely passed on behaves differently on Windows PowerShell 5.1 and PowerShell 7. No
   command fails for an empty path it does not use: the commands that only use the release
   data keep working without `bumpConfigFile`.
3. **Unchanged.** A required key that is missing or `null` fails when the configuration is
   loaded. One check stays an exception to design 2: `backupEnabled` without a backup path
   fails when the configuration is loaded, in every command that loads it. RFC 0034 decides
   where that check belongs.

### Backwards Compatibility

- `Get-PSScriptBuilderConfiguration` shows an empty property where it showed the project root
  (or a path below the project root for a value of white space).
- A script that used an empty path to mean the project root gets an empty value. The value
  `"."` names the project root.
- A build that is given the empty `Build.BackupPath` writes its backups next to the output
  file, as it does for an empty `-BackupPath` today.
- The release commands that fail today for an empty path fail with another message.

## Rationale and Alternatives

- **Empty means not set.** MSBuild: an undefined property "evaluates to an empty string,
  without any diagnostic error or warning". git accepts an empty path setting
  (`git -c core.excludesFile= status`, measured).
- **The error at the place of use.** Only the command knows which path it needs: no command
  reads `outputPath` or `templatePath` today, and a build never reads `dataFile`. .NET
  validates options when they are used by default ("The validation occurs at runtime").
- **In the 1.x line.** The wrong backup location cannot be fixed without changing the value of
  an empty path. .NET counts "Correcting behavior in a subtle corner case" among the changes
  that are weighed, not among those that are ruled out.

Rejected: failing when the configuration is loaded (it would stop projects that work today and
commands that never use the path); keeping the check for both release paths in every release
command (measured: commands that work today would fail).

## Scope

In scope: the rule, the checks at the place of use, tests, help, documentation, changelog
(`Fixed`). Out of scope: what a build does when neither a parameter nor the configuration
names a path (RFC 0034); the paths in the bump configuration, where an empty path is already
rejected.

## Relationship to Other RFCs

Independent of the other RFCs of the split. RFC 0034 builds on the rule "not set".

## Test Plan

Each path option with a missing key, `null`, an empty value and white space: the value of the
property, or the error when loading. Each release command with each release path empty: which
commands fail, and the message; `New-PSScriptBuilderReleaseData` with and without `-WhatIf`.
`backupEnabled` without a backup path. A build that is given the empty `Build.BackupPath`. The
value `"."`. Every case gives the same message on Windows PowerShell 5.1 and PowerShell 7.

The constructor of the release management orchestrator checks today that the path of the
release data is not empty. No test covers that check: without it the whole suite still passes
(measured 2026-12-04 on PowerShell 7). No command can reach it today, because an empty path
becomes the project root. The tests of this RFC cover the check, or what replaces it.

## Unresolved Questions

None.

## Revision Log

- 2026-12-04 — The Test Plan names the check in the constructor of the release management
  orchestrator, which no test covers today.
- 2026-12-03 — Created as part of the split of RFC 0029.
