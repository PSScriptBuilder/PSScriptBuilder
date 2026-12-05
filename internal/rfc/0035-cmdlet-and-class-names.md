# RFC 0035: Cmdlet and Class Names

- **Status:** Draft
- **Type:** Design decision
- **Created:** 2026-12-03
- **Branch:** development

## Summary

2.0.0 renames eight cmdlets, eight parameters and one result type so that the names follow the
PowerShell guidelines and one pattern. Two internal classes are renamed as a refactoring. No
behavior changes, and there are no aliases.

## Motivation

- Two cmdlets carry a plural noun. The guideline: "the noun that you choose for a cmdlet name
  should be singular … even when a cmdlet is likely to act upon more than one item." The analyzer
  rule `PSUseSingularNouns` is switched off in the project for the reason the guideline rules out.
- Seven parameters carry a plural name, for example `-RemoveComments` and
  `-RemoveOutputStatements`. The guideline: "Avoid using plural names for parameters whose value
  is a single element. This includes parameters that take arrays or lists".
- Six cmdlets use the verb `Format` but write to the host and return nothing. `Format-Table` and
  its siblings return objects; a pipeline such as `… | Format-PSScriptBuilderBuildResult |
  Out-File build.log` leaves the file empty.
- The cmdlet that applies the bump configuration, its result type and its display cmdlet carry
  three different nouns: `BumpFiles`, `BumpFilesResult`, `BumpResult`.

## Detailed Design

| 1.x | 2.0.0 |
|---|---|
| `Get-PSScriptBuilderReleaseDataTokens` | `Get-PSScriptBuilderReleaseDataToken` |
| `Update-PSScriptBuilderBumpFiles` | `Invoke-PSScriptBuilderBumpConfiguration` |
| `Format-PSScriptBuilderBumpResult` | `Show-PSScriptBuilderBumpConfigurationResult` |
| `Format-PSScriptBuilderBuildResult` | `Show-PSScriptBuilderBuildResult` |
| `Format-PSScriptBuilderReleaseDataResult` | `Show-PSScriptBuilderReleaseDataResult` |
| `Format-PSScriptBuilderDependencyAnalysis` | `Show-PSScriptBuilderDependencyAnalysis` |
| `Format-PSScriptBuilderTemplateAnalysis` | `Show-PSScriptBuilderTemplateAnalysis` |
| `Format-PSScriptBuilderSourceCoverage` | `Show-PSScriptBuilderSourceCoverage` |
| type `PSScriptBuilderBumpFilesResult` | `PSScriptBuilderBumpConfigurationResult` |
| parameter `-BumpResult` | `-BumpConfigurationResult` |
| `Compress-PSScriptBuilderScript -RemoveComments` | `-RemoveComment` |
| `Compress-PSScriptBuilderScript -RemoveBlankLines` | `-RemoveBlankLine` |
| `Compress-PSScriptBuilderScript -RemoveOutputStatements` | `-RemoveOutputStatement` |
| `Export-PSScriptBuilderDependencyGraph -IncludeEdgeTypes` | `-IncludeEdgeType` |
| `New-PSScriptBuilderProject -NoSampleFiles` | `-NoSampleFile` |
| `Update-PSScriptBuilderReleaseData -UpdateBuildDetails` | `-UpdateBuildDetail` |
| `Update-PSScriptBuilderReleaseData -UpdateGitDetails` | `-UpdateGitDetail` |

The rules behind the table:

1. A cmdlet noun and a parameter name are singular, also for a switch and for a parameter that
   takes a list. `PSUseSingularNouns` is enabled again.
2. A cmdlet that writes a report to the host has the verb `Show`.
3. A `Get` cmdlet and its display cmdlet share the noun (`Get-…DependencyAnalysis`,
   `Show-…DependencyAnalysis`).
4. A cmdlet that carries something out names what it carries out or changes. Its result type is
   that noun plus `Result`, and its display cmdlet and the parameter of that cmdlet carry the
   same name (`Invoke-…Build`, `…BuildResult`, `Show-…BuildResult -BuildResult`).
5. The bump configuration is a list of instructions; the cmdlet that carries it out is
   `Invoke-…BumpConfiguration`, next to `Get-…` and `Test-…BumpConfiguration`.
   `Update-PSScriptBuilderReleaseData` keeps its verb: it changes the release data themselves.
6. The other type names stay.
7. A class that does something carries its reference word in the singular; the plural is for
   classes that bundle like values (`…Options`, `…Counts`) or constants (`…WellKnownFileNames`).
   `PSScriptBuilderBumpFilesProcessor` becomes `PSScriptBuilderBumpFileProcessor`, and
   `PSScriptBuilderBumpFilesValidator` becomes `PSScriptBuilderBumpConfigurationValidator`,
   because it validates the bump configuration.
8. A property that holds a collection has a plural name; the parameter that fills it is
   singular (`-IncludePath` and `IncludePaths`). .NET: "DO name collection properties with a
   plural phrase describing the items in the collection".

## Rationale and Alternatives

- **Verbs.** `Format`: "Arranges objects in a specified form or layout". `Show`: "Makes a
  resource visible to the user." `Invoke`: "Use the `Invoke` verb to perform synchronous
  operations … Use the `Start` verb to begin asynchronous operations". Desired State
  Configuration has the same family with `Get-`, `Test-` and `Start-DscConfiguration`.
- **Singular rule checked.** The rule tests the last word of the name. Its test for Windows
  PowerShell, applied to every cmdlet name of the module, reports only `Files`, `Tokens` and
  `Data`; `Data` is on the rule's allow list. The word list it uses on PowerShell 7 was not
  available for the check.
- **Parameter names.** A switch has a single value, so the guideline covers it. Of the 231
  distinct switch names in the five core modules of PowerShell 7, 13 are plural; `Get-ChildItem
  -File` and `-Directory` are singular although they select many items.
- **Class names.** Of the public .NET classes that end in a noun such as `Processor`, `Validator`
  or `Manager`, 8 of 455 have a word ending in "s" before it; 39 names end in `Options`.
- **Rejected:** `Update-…BumpFile` (reads as "update the bump configuration file");
  `Invoke-…Bump` (reads as "increase the version"); a new word for "bump" (no clearly better one;
  it would also rename the key, the file name and two more cmdlets); keeping `Format` and
  returning text (a change of behavior); `Show-…AnalysisResult` (breaks the pair with `Get-…`);
  dropping `Result` from type names (two kinds of type names); an exception from the singular
  rule for `…Details`; aliases for the old names.

## Backwards Compatibility

Released in 2.0.0. A minor release before it lists the changes under `Deprecated` in the
changelog, and the migration page for 2.0.0 has a table of old and new names. Nothing in the code
announces them.

- A call of an old name is an error. In a pipeline whose later command no longer exists, the
  first command does not run either, so the generated build and release scripts of 1.x fail
  without changing anything.
- A script that calls `Update-PSScriptBuilderReleaseData` on a line of its own and then
  `Update-PSScriptBuilderBumpFiles` raises the version in the release data and leaves the files
  as they were. After the name is corrected, only the second command is run again.
- Scripts that name the type `PSScriptBuilderBumpFilesResult` or write `-BumpResult` have to be
  changed; passing the result through the pipeline or by position keeps working.
- An old parameter name fails with "A parameter cannot be found that matches parameter name".
  The generated release script of 1.x passes `UpdateBuildDetails`. The seven singular names
  already bind on 1.x, because each is an unambiguous beginning of the old name, also as a key
  in a splatted hashtable. A script can therefore use them before the upgrade. This does not
  hold for `-BumpConfigurationResult`.

The two internal classes are not part of the public interface. Renaming them breaks nothing and
is done as a step of its own, independent of 2.0.0.

## Scope

In scope: the names in the table, the analyzer settings, generated scripts, examples, tests, help
and documentation that use the old names. The old addresses of the renamed cmdlet pages lead to
the new pages; how is chosen when it is implemented. Out of scope: any change of behavior, the
key `bumpFiles` of the bump configuration.

## Relationship to Other RFCs

Independent of the other RFCs of 2.0.0 in content. It shares the release, the announcement and
the migration page with them; the examples in RFC 0034 use the new names.

## Test Plan

Each new name exists and each old name does not, on Windows PowerShell 5.1, PowerShell 7 and
Linux; each old parameter name fails and each of the seven singular names binds on 1.x and
2.0.0; the analyzer run with `PSUseSingularNouns` enabled reports nothing on both PowerShell
versions; the existing tests of the renamed cmdlets pass under the new names; the documentation
site is built and an old cmdlet address opens the new page.

## Unresolved Questions

None.

## Revision Log

- 2026-12-03 — Created.
