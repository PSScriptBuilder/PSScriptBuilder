# RFC 0034: The Build Reads the Configuration

- **Status:** Draft
- **Type:** Fix and design decision
- **Created:** 2026-12-03
- **Branch:** development

## Summary

From 2.0.0 the build commands read the `build` section of the configuration. A parameter that is
given wins, then the configuration, then the default. The configuration names the template file
and the output file, three keys are renamed, and no section or key is required any more.

## Motivation

Measured on 1.4.0 (Windows PowerShell 5.1 and PowerShell 7):

- With `backupEnabled: true`, `writeSourceMap: true` and `syntaxValidationEnabled: false` in the
  configuration, a build writes no backup and no source map and still fails on a syntax error.
  No message tells. The values apply only when the build script passes them on.
- `templatePath` and `outputPath` hold directories, while the parameters of the same name expect
  files.
- A configuration without the `release` section is rejected, although a project that only builds
  needs none.
- `-EnableBackup` without `-BackupPath` writes the backup next to the output file. The same
  combination in the configuration makes every command that reads the configuration fail.

## Detailed Design

### 1. One rule for every build setting

| Configuration key | Parameter | Default |
|---|---|---|
| `templatePath` | `-TemplatePath` | none |
| `outputPath` | `-OutputPath` | none |
| `backupPath` | `-BackupPath` | directory of the output file |
| `orderedComponentsKey` | `-OrderedComponentsKey` | `ORDERED_COMPONENTS` |
| `backupEnabled` | `-EnableBackup` | off |
| `syntaxValidationEnabled` | `-SkipSyntaxValidation` | on |
| `sourceMapEnabled` | `-EnableSourceMap` | off |

A parameter that is given applies. Otherwise the value from the configuration applies. Otherwise
the default applies. A switch counts as given with either value, so `-EnableBackup:$false`
overrides `backupEnabled: true`.

The rule applies to `Invoke-PSScriptBuilderBuild` for all seven settings, and to
`Watch-PSScriptBuilderProject` for all seven in its build mode and for `templatePath` in its
script mode, where the template is only watched. It applies to `Test-PSScriptBuilderTemplate`
and `Get-PSScriptBuilderTemplateAnalysis` for `templatePath` and `orderedComponentsKey`, and to
`New-PSScriptBuilderTemplate` for `orderedComponentsKey`. `-TemplatePath` and `-OutputPath`
become optional, except `-OutputPath` of `New-PSScriptBuilderTemplate`.

The watcher reads the configuration at every build. The parameters given at its start keep
winning; the project and the watched files are fixed at its start. A change of the configuration
alone starts no build. A configuration that cannot be read fails that build like any build error,
and the watcher keeps running.

### 2. Parameter values

A string parameter of the table that is given with an empty value, white space or `$null` is an
error that names the parameter. It is not treated as absent: such a value comes from an unset
variable, and falling back to the configuration would build something else than the caller meant.

### 3. The configuration format

- `templatePath` and `outputPath` name files.
- Renamed: `writeSourceMap` → `sourceMapEnabled`, `release.dataFile` → `release.dataPath`,
  `release.bumpConfigFile` → `release.bumpConfigurationPath`. The properties of the object that
  `Get-PSScriptBuilderConfiguration` returns are renamed with them, also in its `-Flat` form
  (`BuildWriteSourceMap` → `BuildSourceMapEnabled`, and so on). The switch `-WriteSourceMap`
  becomes `-EnableSourceMap`. There are no aliases and the old names are not accepted.
- No section and no key is required. What is missing is not set; the command that needs a path
  reports it and names the option (RFC 0033). An unknown key remains an error. The file still
  marks the project root; `{ }` is a valid configuration.
- The check "backup is enabled but backup path is not configured" at load is removed. Without a
  backup path the backup lies in the directory of the output file, as with the parameters today.
- The configuration carries no format version and no `$schema` key.

### 4. Which configuration

The five commands of section 1 get `-ProjectRoot`, with the behavior RFC 0031 defines.

- Without `-ProjectRoot` the command searches from the current location. Where no configuration
  is found, it works on parameters and defaults.
- With `-ProjectRoot` on a directory without configuration file the command fails, also when
  every path is given as a parameter.
- A configuration that is found is always read. One that is invalid fails the command, also when
  every path is given as a parameter.

### 5. Errors before anything is written

- Neither parameter nor configuration names the template or the output file, where the command
  needs that file: the message names the parameter and the key, and says whether a
  configuration was found.
- The template path is a directory, or the output path is an existing directory: the message
  names the path, says that it is a directory, and names the source of the value, for example
  `The template path '…\build\Templates' is a directory. 'build.templatePath' in
  '…\psscriptbuilder.config.json' must name the template file.`

Where the build shortens a path in a message, it uses the project it works on.

### 6. Generated files

`New-PSScriptBuilderProject` writes `templatePath` and `outputPath` as the files it creates, the
other five build settings with their defaults, and the `release` section only with
`-IncludeReleaseManagement`. `New-PSScriptBuilderConfiguration` knows no file names; it writes
the five other build settings and neither the two paths nor a `release` section.

The generated build script passes the collector and `-ProjectRoot $PSScriptRoot` and no setting
that the configuration holds.

## Rationale and Alternatives

- **Precedence.** clig.dev ("Apply configuration parameters in order of precedence", flags before
  project-level configuration), Cargo ("take precedence over environment variables, which take
  precedence over configuration files"), PSScriptAnalyzer ("Providing settings explicitly takes
  higher precedence over this implicit mode").
- **Nothing required.** TypeScript ("The "compilerOptions" property can be omitted"), pyproject
  ("Tools should not require the existence of the [build-system] table").
- **Key names.** `…Path` matches the parameters and the PowerShell guideline for path parameters;
  `bumpConfigurationPath` spells the word as the cmdlets do (.NET: "DO NOT use abbreviations or
  contractions as part of identifier names"). `syntaxValidationEnabled` stays affirmative (.NET:
  "DO name Boolean properties with an affirmative phrase"), and `-SkipSyntaxValidation` stays
  because a switch that is not given is false.
- **Rejected:** keys `templateFile`/`outputFile` (differ from the parameters); aliases, or 1.x
  accepting the new names (two names for one thing); an empty parameter treated as absent; a
  format version (Docker Compose made its own obsolete; an unknown key already fails loudly);
  reading the configuration once when the watcher starts (its script mode would then differ).
- **Not now, additive later:** source directories in the configuration, a JSON Schema file for
  editors, a configuration fallback for `-OutputPath` of
  `Resolve-PSScriptBuilderSourceLocation` and `Get-PSScriptBuilderSourceCoverage`.

## Backwards Compatibility

Released in 2.0.0. A minor release before it lists the changes under `Deprecated` and in the
documentation; nothing in the code announces them. The migration page for 2.0.0 names each change
with what to do.

- Every configuration that 1.x generated contains old keys and fails with "Unknown configuration
  option" in every command that reads it, the release commands included. It has to be edited
  once. `-WriteSourceMap` no longer exists, and the abbreviations `-En` and `-Enable`, which
  meant `-EnableBackup`, become ambiguous and fail.
- A `templatePath` or `outputPath` that names a directory fails with the message of section 5.
  One case cannot be detected: an `outputPath` such as `.\build\Output` whose directory does not
  exist yet is written as a file of that name.
- A script that builds a path from the configuration object, such as
  `Join-Path $config.Build.TemplatePath 'MyProject.ps1.template'`, no longer finds the file once
  the key names it. These lines are dropped, because the build reads the configuration itself.
- A value in the configuration that the build script did not pass on now takes effect.
- A configuration that is invalid now fails the build.
- `-BackupPath ''` and `-OrderedComponentsKey ''` are errors.

Not breaking: optional sections and keys, and the removed backup check.

## Scope

In scope: the five commands of section 1, the configuration validator and options, the generated
configuration, build script and examples, help and documentation the change makes untrue.
Out of scope: cmdlet names (RFC 0035), the three items listed as "additive later".

## Relationship to Other RFCs

Requires RFC 0029 (project per command call), RFC 0031 (`-ProjectRoot`), RFC 0032 (caller paths
from the location, configuration paths from the project root) and RFC 0033 ("not set"). Its
examples use the cmdlet names of RFC 0035. It resolves the finding "In a generated project, the
build fields of the configuration have no effect".

## Test Plan

On Windows PowerShell 5.1, PowerShell 7 and Linux: each of the seven settings from parameter,
configuration and default, including `-Switch:$false`; the five commands; empty, white-space and
`$null` parameter values; a configuration with `{ }`, without `release`, with an old key; no
configuration found; `-ProjectRoot` without configuration; template and output as directories;
backup without backup path; the watcher after a changed and after a broken configuration; the
configuration and the build script that `New-PSScriptBuilderProject` and
`New-PSScriptBuilderConfiguration` generate.

## Unresolved Questions

None.

## Revision Log

- 2026-12-03 — Created as part of the split of RFC 0029.
