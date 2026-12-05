# RFC 0031: Project Root Interface

- **Status:** Draft
- **Type:** Design decision
- **Created:** 2026-12-03
- **Branch:** development

## Summary

The project root becomes a parameter of the commands that read the project's configuration.
`Get-PSScriptBuilderProjectRoot` becomes public. `Set-PSScriptBuilderProjectRoot` and
`$Global:PSScriptBuilderProjectRoot` are deprecated and removed in 2.0.0.

## Motivation

RFC 0029 stops storing a discovered root but keeps the set root: an input that is given before
the call and silently applies to every later one. Removing it needs a way to name the project
on the call itself.

## Detailed Design

1. **`-ProjectRoot`** on every command that reads the project's configuration, and only on
   those. A `[string]`, taken literally: an existing directory on a file system drive that
   holds the configuration file. No search starts from it. A relative value refers to the
   current location. An empty value is an error, not an absent parameter. No alias, no
   pipeline input.
2. **Precedence.** In the 1.x line: `-ProjectRoot`, then a set root, then the upward search of
   RFC 0029. From 2.0.0: `-ProjectRoot`, then the search.
3. **`Get-PSScriptBuilderProjectRoot`** is exported. No parameters. It returns the root that a
   call without `-ProjectRoot` works on, as a `[string]`, and throws an
   `InvalidOperationException` when there is none. The module keeps using it.
4. **Deprecation.** A minor release before 2.0.0 announces it under `Deprecated` in the
   changelog and in the documentation. `Set-PSScriptBuilderProjectRoot` writes a warning on
   every call: "Set-PSScriptBuilderProjectRoot is deprecated and will be removed in 2.0.0. Base
   the paths in your script on $PSScriptRoot, and use -ProjectRoot where a command offers it."
   Its help describes the change. The "no project found" error stops recommending the cmdlet.
   The variable cannot warn.
5. **Generated scripts, examples, guides and the module's own build script** set no root. They
   build their paths on `$PSScriptRoot` and pass the root to the commands that take it.
6. **2.0.0** removes the cmdlet and the variable, and with them the warning that RFC 0029 adds
   to `New-PSScriptBuilderConfiguration`. A variable that a script still assigns is ignored.

### Backwards Compatibility

- **1.x:** The parameter and the cmdlet are additions. The abbreviations `-Pr` (Windows
  PowerShell 5.1, on `Update-PSScriptBuilderReleaseData`) and `-Pro` (PowerShell 7) become
  ambiguous. The warning stops a call where warnings are errors; `-WarningAction
  SilentlyContinue` silences it.
- **2.0.0:** A call of the removed cmdlet is an error, but it does not stop a script: the
  commands after it work on the project of the current location. Generated build and release
  scripts of the 1.x line contain such a call. A script that assigns the variable runs, and the
  assignment has no effect. The changelog names both under `Removed`. A root set once for the
  session no longer exists.

## Rationale and Alternatives

- **Exactly the commands that read the configuration.** Tools separate "this project" (cargo
  `--manifest-path`, dotnet `--project`) from "run as if started there" (git `-C`). A command
  that reads nothing from the project has no use for the parameter.
- **The name.** No standard exists. "Root" is the term for the directory of the project's
  marker file: Cargo calls it the "package root", uv the "project root", pytest the "rootdir".
- **Literal value.** git `--git-dir`, npm `--prefix` and dotnet fail on a subdirectory instead
  of searching (measured). uv searches and is the exception.
- **A plain path from the query.** `git rev-parse --show-toplevel`, `npm prefix`.
- **A warning.** Justified where the reader can act, the removal is dated and a replacement
  exists (Software Engineering at Google, ch. 15). The text names the replacement (.NET CA1041).
- **Paths on `$PSScriptRoot`.** PowerShell Practice and Style, "Naming Conventions": "base your
  paths off of $PSScriptRoot".
- **Plain removal.** Removing a feature outright after its deprecation period is the practice
  (Django release process, NumPy NEP 23).

Rejected: `-Path` as the name; an object with the source of the root; a search starting from
the value; the `[Obsolete]` attribute (does not reach `-WarningVariable`); a link in the
warning; `Push-Location $PSScriptRoot` in generated scripts; an error in 2.0.0 when the
variable is still assigned; a cmdlet stub in 2.0.0 that only throws.

## Scope

In scope: the steps above with tests, help, documentation and changelog. Out of scope: the base
of a relative path (RFC 0032) and a build that reads the configuration (RFC 0034).

## Relationship to Other RFCs

Requires RFC 0029. RFC 0034 adds the parameter to the commands it lets read the configuration.

## Test Plan

`-ProjectRoot` on each command with: a root, a subdirectory, a missing directory, a file,
another provider's drive, a relative value, an empty value. The precedence with a set root. The
public query inside and outside a project. The warning, with `-WarningVariable` and
`-WarningAction`. A generated build and release script started from outside the project.

## Unresolved Questions

None.

## Revision Log

- 2026-12-03 — Created as part of the split of RFC 0029.
