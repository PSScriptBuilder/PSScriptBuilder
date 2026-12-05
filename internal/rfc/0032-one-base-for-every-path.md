# RFC 0032: One Base for Every Path

- **Status:** Draft
- **Type:** Design decision
- **Created:** 2026-12-03
- **Branch:** development

## Summary

From 2.0.0 a relative path that the caller gives to a command is resolved against the current
PowerShell location, as PowerShell cmdlets do. A path from a file of the project keeps the
project root as its base. The 1.x line is unchanged.

## Motivation

A caller's relative path is resolved against the project root by most commands today. That
differs from PowerShell's cmdlets, it makes a build depend on a configuration file it never
reads, and once the set root is gone (RFC 0031) the caller can no longer name that base.

## Detailed Design

1. **The rule.** A path from a file of the project (configuration, bump configuration) is
   resolved against the project root. A path from the caller is resolved against the PowerShell
   location, through PowerShell's own path resolution. No path has two bases.
2. **When.** A caller's path is resolved once, when the command receives it (RFC 0029 does this
   for collectors). A relative path is an error while the location is on a drive of another
   provider (RFC 0028); a full path works from any location.
3. **No project where none is read.** A command that reads no project file runs outside any
   project, with relative and with full paths.
4. **Display.** The rule covers the paths a command receives, not the paths it shows. Where the
   module shortens a path for display, it stays relative to the project root, and the full path
   is shown outside a project. Showing a path never requires a project.
5. **Path properties of a collector.** A relative value assigned directly is resolved when
   collecting, against the location at that moment. It is not rejected.
6. **Transition.** The 1.x line keeps the project root as the base and writes no warning. The
   change is announced under `Deprecated` in the changelog of a minor release and in the
   documentation. 2.0.0 applies the rule.
7. **Preparation.** Before the change, the commands resolve their paths themselves and hand
   full paths to the classes. This is a step of its own that changes no behavior.
8. **A path that does not exist.** `New-PSScriptBuilderCollector` accepts a path that does not
   exist when the collector is created, and writes no warning. When the collector runs, an
   include path, an include file or an exclude path that still does not exist is an error.
   Today a missing exclude path is skipped without a message, and the two include parameters
   also warn when the collector is created.

### Backwards Compatibility

In 2.0.0 a relative path resolves differently where the location is not the project root:

- An input path names a different place. It fails where nothing is found there, and it reads
  what is there where something is.
- An output path is written below the location, and missing directories are created.
- A relative `-ExcludePath` names a different place as well. Where nothing is found there, the
  collector fails when it runs (design 8); before, a missing exclude path was skipped without
  a message, so a script that names an exclude path that never exists now fails.
- `New-PSScriptBuilderCollector` no longer warns for an include path or include file that does
  not exist yet.
- A path that starts with `~` or with a PowerShell drive resolves as PowerShell resolves it;
  today it is not resolved that way.

`New-PSScriptBuilderProject` and `New-PSScriptBuilderConfiguration` already use the location
and do not change. Scripts that build their paths on `$PSScriptRoot` are not affected.

## Rationale and Alternatives

- **The rule.** PowerShell identifies an item "relative to the current working location"
  (about_Path_Syntax). Cargo states both halves: for the `--config KEY=VALUE` option "paths are
  relative to the current working directory", for configuration files "relative to the parent
  directory of the directory where the config files were defined". TypeScript resolves the
  paths of its `include` setting "relative to the directory containing the `tsconfig.json`
  file", Docker Compose "relative to the base file".
- **Counter-example.** Gradle resolves a relative path in a build script "relative to the
  project directory". There the build script is the project file; here the paths are
  parameters of commands that are also typed by hand.
- **Display.** Pester: "Coverage reports record file paths relative to a root directory so they
  stay stable across machines and CI agents."
- **No warning.** Warnings are used sparingly. A warning on every relative path would also
  reach every script that runs from the project root and needs no change.
- **Existence is checked when the collector runs.** `-ExcludePath` names one directory, not a
  pattern, so a path that is not there is a mistake, or a directory that an earlier step of
  the script still has to create. Checking at the run allows the second and catches the first.
  .NET does the same: the constructor of `DirectoryInfo` "does not check if a directory exists.
  This constructor is a placeholder for a string that is used to access the disk in subsequent
  operations." No warning when the collector is created: for a mistyped path it repeats the
  error that follows, and for a path created later it is wrong (clig.dev: "Signal-to-noise
  ratio is crucial.").

Rejected: keeping the project root as the base; a warning in the 1.x line; a switch for the new
behavior (a full path already behaves the same before and after); rejecting relative values in
the collector's path properties; showing paths relative to the location; skipping a missing
exclude path, as tools do whose excludes are patterns (git, tar).

## Scope

In scope: the rule, the preparation, tests, help, documentation, changelog. Out of scope: a
build that reads the configuration (RFC 0034); paths read as wildcard patterns (RFC 0030).

## Relationship to Other RFCs

Requires RFC 0029. Touches the same code as RFC 0030; `README.md` states the order of the two.

## Test Plan

Each command that takes a path: a relative path from the project root, from a subdirectory,
from outside any project and from another provider's drive; a full path from another provider's
drive; a path starting with `~` and with a PowerShell drive. A collector created in one
location and collected in another. The same relative input path from two projects of the same
layout. A relative exclude path next to a full include path. An include path, an include file
and an exclude path that do not exist: no warning when the collector is created, an error when
it runs, and no error when the path was created in between. The display of a path inside and
outside a project.

## Unresolved Questions

None.

## Revision Log

- 2026-12-03 — Created as part of the split of RFC 0029.
