# RFC 0029: The Project Context Per Command Call

- **Status:** Implemented (2026-12-04) — implemented in seven steps, each measured on a patched copy of the module before it was applied; not yet released
- **Type:** Fix and design decision
- **Created:** 2026-11-06
- **Branch:** development

## Summary

Two pieces of state outlived the call that created them: release management kept the
configuration it loaded first for the rest of the session, and the project root found by
auto-discovery was kept for the session as well. Working on a second project in the same session
therefore went wrong without a message:

- After `Set-PSScriptBuilderProjectRoot` to the second project, the release cmdlets still updated
  the first project's release data — and wrote its version into the second project's files where
  both projects name the same bump files.
- After `Set-Location` into the second project, with the root found by auto-discovery, the release
  cmdlets and the build kept working on the first project, and
  `New-PSScriptBuilderConfiguration -Force` in another directory overwrote the first project's
  configuration.

This RFC states the invariant the code violated and removes both pieces of state: the
configuration is read at every call and handed to release management, which no longer fetches it
on its own, and a discovered root applies only to the call that discovered it. Nothing derived
from the project outlives the call.

This RFC is the core of a larger draft that was split on 2026-12-01. The interface to the project
root, the base of a relative path and empty configuration paths have RFCs of their own; see
"Relationship to Other RFCs".

## Motivation

The findings were measured on Windows PowerShell 5.1.26100.9711 and on PowerShell 7.6.10 while
this RFC was written, and findings 1 to 5 and 7 again with the released 1.4.0 on Windows
PowerShell 5.1.19041.7802 and PowerShell 7.6.9 (2026-11-28 and 2026-12-01), except the run of
examples 11 and 12 in finding 1, which was not repeated; each through the built module in one
session with two projects; all runs behave identically. Both caches exist since v1.0.0
(2026-04-14) and therefore affect every released version.

1. **Release management uses the first project of the session.** The orchestrator takes the
   configuration from `[PSScriptBuilderConfiguration]::GetCurrent()`, a singleton loaded once and
   never invalidated outside of tests. With projects A and B in one session:
   - Root A, `Update-PSScriptBuilderReleaseData -Patch`: A 0.1.0 → 0.1.1.
   - Root B, `-Minor`: **A 0.1.1 → 0.2.0, B stays 0.1.0**; `Get-PSScriptBuilderReleaseData` with
     root B returns A's data.
   - The shipped examples reproduce it: `11-mixed-bump-mode\Run-Example.ps1`, then
     `12-full-workflow\Run-Example.ps1` in one session (on copies) left example 11 at 1.0.2 and
     example 12 at 1.0.0, although both scripts call `Set-PSScriptBuilderProjectRoot -Path
     $PSScriptRoot` and `using module` does not reload the module.
2. **Mixed state in bump files.** The data file and bump configuration paths are resolved when the
   configuration is first loaded, the bump file paths when bumping. With the same bump
   configuration in A and B, root A `-Patch` and bump, then root B `-Minor` and bump left A's data
   at 0.2.0 with A's file at 0.1.1, and B's data at 0.1.0 with B's file at 0.2.0 — A's version, in
   B's file, through A's bump configuration. No warning, no error.
   The mixed state follows a switch with `Set-PSScriptBuilderProjectRoot`; after a switch with
   `Set-Location` the first project is changed consistently instead (finding 4). Where the two
   projects name different bump files, the bump after a switch with
   `Set-PSScriptBuilderProjectRoot` fails, because the first project's file is looked for in the
   second project.
3. **Configuration changes are ignored, and the query confirms them anyway.** After changing
   `release.dataFile` during the session, `-Patch` still updated the file from the first load.
   Measured in the same session: `Get-PSScriptBuilderConfiguration` reports the **new** path while
   `Update-PSScriptBuilderReleaseData -Minor` moves the **old** file from 0.1.1 to 0.2.0 and leaves
   the new one at 0.1.0. The two reach the same setting by different routes — the query calls the
   constructor and reads the file, the release cmdlets take the singleton of the first call. A user
   who changes the setting, checks it and then runs the command is told the change applies and
   watches it not apply.
4. **The discovered root is kept for the session.** `Get-PSScriptBuilderProjectRoot` stores it in
   `$Global:PSScriptBuilderProjectRoot`, the variable `Set-PSScriptBuilderProjectRoot` sets, and
   never searches again. Discovered in A, then `Set-Location B` and `-Minor`: A 0.1.1 → 0.2.0,
   B stays 0.1.0. Every command that resolves a project path is affected (derived from the code).
   Measured for release management and for the build: a collector created in A, then
   `Set-Location B` and `Invoke-PSScriptBuilderBuild` with a relative output path wrote A's output
   while the location was B, and from a directory outside any project the build of A ran just the
   same.
5. **`New-PSScriptBuilderConfiguration` overwrites another project's configuration.** Discovered
   in A, then in the empty directory C: without `-Force` the error names
   `…\A\psscriptbuilder.config.json`; with `-Force` A's configuration was reset to the defaults
   (`backupEnabled` `true` → `false`) and C got none. The help promises the root set with
   `Set-PSScriptBuilderProjectRoot`, otherwise the current directory.
6. **The documentation carries the defect as a known issue.** Since 1.4.0,
   `docs/troubleshooting.md` has the entry "Known issue: release management uses the first
   project of the session", which advises a new PowerShell session for each project. It describes
   the behavior this RFC removes. The entry before it, "Wrong project root", concerns the
   explicitly set root (finding 7) and is not affected.
7. **An explicit root applies for the session**, as documented. After
   `Set-PSScriptBuilderProjectRoot -Path A`, the first statement of A's generated build script, a
   release command typed in B's directory still updates A — measured on 1.4.0, and unchanged by
   this RFC. Every generated build and release script sets the root this way. This RFC leaves it
   as it is for the 1.x line; the stored root itself is removed in 2.0.0 by RFC 0031.
   With the root set this way, `New-PSScriptBuilderConfiguration -Force` in another directory
   overwrites A's configuration as well — the damage of finding 5 by another route, measured on
   1.4.0 and not removed by this RFC, which adds a warning for it (contract item 5).

Findings 8 and 9 of the earlier draft — empty paths that become the project root, and two rules
for the base of a relative path — moved to RFC 0033 and RFC 0032.

**Why no test found it:** `internal/test-strategy.md` prescribes
`[PSScriptBuilderConfiguration]::Reset()` in `BeforeAll` and `AfterAll`, and the example tests run
each example in its own process. The fixture removed the very state whose lifetime the defect
consisted of, so the suite could not observe it (Meszaros, *xUnit Test Patterns*, "Interacting
Tests"). The consequence for this RFC is in the Test Plan: the end-to-end tests are shown to fail
against the old behavior before they are trusted.

**Damage.** Silent wrong writes since 1.0.0, in every released version up to 1.4.0, triggered by
more than one project in one session. Two different damages: wrong version numbers (findings 1, 2
and 4), reconstructible by comparing the release data file with the bump files; and a lost
configuration (finding 5), destructive and not reconstructible without version control. A third
effect damages no file but is a silent wrong result: after a change of location the build builds
the project left and reports success (finding 4).

## Design Decision: The Contract

### The invariant

> **A call works on at most one project. If it needs one, it determines it once in that call, in
> one place, and every path and every setting that comes from the project derives from that one
> decision. Nothing of it outlives the call.**

"At most one" rather than "exactly one": a command whose paths are all absolute reads nothing from a
project and needs none, and a command that creates a project has none yet. "Comes from the project"
rather than "every path": an absolute path from the caller comes from the caller.

The defect findings are not separate defects. They are ways of violating this one sentence:

| Finding | Part violated |
|---|---|
| 1 | *once in that call* — the configuration comes from the first call of the session |
| 2 | *that one decision* — two roots in one call: A for the data file, B for the bump files |
| 3 | *once in that call* — as 1, visible in the configuration's content |
| 4 | *once in that call* — the root comes from an earlier call |
| 5 | *in one place* — a resolution for an existing project answers a command that creates one |

Finding 7 does not violate it by the letter: an explicitly set root is an *input* to the
resolution, not something derived from the project (see Rationale). It leads to the same
experience, though; it stays for the 1.x line and is removed in 2.0.0 (RFC 0031).

### What this RFC establishes

The invariant is the rule for the whole module. This RFC establishes the part the defect broke;
the RFCs split out of this one carry the rest.

| Part of the invariant | After this RFC |
|---|---|
| *Nothing of it outlives the call* | Holds for every command: the module keeps neither the configuration nor a discovered root. |
| *once in that call, in one place* | Holds for the eight release cmdlets and `Get-PSScriptBuilderConfiguration`: the command determines the root, loads the configuration and hands it on. The build commands still look the root up in several places within one call. Every lookup gives the same root as long as neither the set root nor the location changes during the call; making it one place is the subject of RFC 0032. |
| *derives from that one decision* | Holds for release management: the data file, the bump configuration and the bump files of one call come from one configuration. The Git details of a release run do not come from the project yet: `-UpdateGitDetails` asks Git in the current location, not in the project root. That is an open finding in `internal/findings.md`, for which an RFC of its own is planned. |

### The contract

1. **Nothing derived from a project outlives the call.** The module keeps neither the
   configuration nor a discovered root.
2. **The configuration is read at every call that needs it.**
3. **A discovered root applies to the call only** — the next call searches from its own location.
   **An explicitly set root applies for the session**, unchanged in the 1.x line.
4. **The resolution for an existing project:** the root set with
   `Set-PSScriptBuilderProjectRoot`, otherwise upward search from the current PowerShell location,
   otherwise an error. The resolution writes into neither of them.
5. **Where a new project is created is a second question.**
   `New-PSScriptBuilderConfiguration` takes its `-Path`, otherwise the set root, otherwise the
   current location; `New-PSScriptBuilderProject` takes its `-Path`, otherwise the current
   location. Neither searches, and neither fails because no project exists; a path that is not on
   a file system drive still fails (RFC 0028). Each question is answered where it is asked, so
   neither needs a switch to tell them apart.
   When `New-PSScriptBuilderConfiguration` is called without `-Path` and the current location
   lies outside the set root, it writes a warning before anything is written, naming both
   directories and `-Path` as the way to choose. The default itself stays until 2.0.0, which
   removes the set root.
6. **A command that needs the configuration determines the root, loads the configuration once and
   passes that one object on.** Release management receives it and fetches nothing on its own.
7. **A path from the configuration file or from the bump configuration is resolved against the
   root the configuration was loaded from.** The base is the one it has today.

## Detailed Design

### Two steps, not one resolution

Determining the project and loading its settings are two steps:

| Step | Produces | Reads |
|---|---|---|
| `Get-PSScriptBuilderProjectRoot` | the project root | the set root, and the file system while searching |
| `PSScriptBuilderConfiguration.FromProjectRoot` | the configuration, with its paths made absolute | `psscriptbuilder.config.json` |

A command that needs only a root takes the first step; a command that needs settings takes both.
Collapsing them would make the root resolution fail on an invalid configuration file, where
today it answers. `Get-PSScriptBuilderProjectRoot` stays a private function in this RFC and
returns the root as a string; it no longer stores what it finds.

### What a command determines, and what it passes on

A command is the composition root (Seemann/van Deursen, *Dependency Injection Principles,
Practices, and Patterns*, ch. 4): it determines the project and loads the configuration once, and
passes the configuration to the classes that do the work. **It passes one value, because the
configuration carries its own project.** A root and a configuration cannot be mismatched within
a call, because there is only one object.

    [PSScriptBuilderConfiguration]
        ProjectRoot    : string      # new: the root this configuration was loaded from
        ConfigFilePath : string      # new: the file it was read from
        ConfigFileName : string      # unchanged
        Release        : …           # unchanged
        Build          : …           # unchanged

`FromProjectRoot([string] $projectRoot)` reads `psscriptbuilder.config.json` from the root and
is the one way to load a configuration; `CreateDefault()` stays. The constructor takes the
parsed data, the root and the file name, and reads nothing. `Current`, `IsLoaded`, `Load()`,
`Set()`, `Reset()`, `GetCurrent()` and both present constructors are removed.

**No context object.** An earlier draft had a type holding the root, its source, the configuration
file and the configuration. It is not in this design: the configuration already carries its root, so
a wrapper prevents no mismatch, and its two extra values are read by no class. The criterion for
introducing one later is in the Rationale.

### Who resolves a path, and against what

    psscriptbuilder.config.json  ─► project root  ─► absolute when the configuration is loaded
    bump configuration           ─► project root  ─► absolute when bumping, via the configuration

Both share their base, the directory of `psscriptbuilder.config.json`, and become absolute at
different moments: the configuration's own paths when it is read, the bump files' paths when a
bump runs, because that is when they are first looked at.

- **`GetRootedPath([string] $path, [string] $projectRoot)` is new.** It returns a rooted path
  unchanged, normalizes the separators, combines and normalizes `.` and `..` — everything
  `GetProjectRootedPath` does except fetching the root, which the caller now supplies. For an
  empty path it returns the root, as today; RFC 0033 changes that.
- **Configuration and release management use it throughout.** The loader reads the absolute file
  path it is given. The two options classes receive the root and root their paths through it.
  The bump files processor receives the root of the configuration from the orchestrator and
  roots the bump files' paths through it; it depends on the one value it uses, not on the
  configuration. The two file managers receive absolute paths. After this RFC nothing below
  `src/Classes/Configuration` and `src/Classes/ReleaseManagement` refers to
  `GetProjectRootedPath`, and a test keeps it that way.
- **Two unused methods go with it.** `Exists()` of both file managers and `Save()` of the bump
  configuration file manager have no caller in `src`, and `Exists()` holds the only remaining
  calls of `GetProjectRootedPath` in those two classes.
- **`GetProjectRootedPath` stays for the build side** — six classes and ten cmdlets — until
  RFC 0032 replaces it there.
- **The display of a path asks the resolution instead of reading the stored root.**
  `GetProjectRelativePath` shortens a path for output and reads
  `$Global:PSScriptBuilderProjectRoot` directly today. With a discovered root no longer stored,
  it would show full paths for every project found by search. It therefore asks the root
  resolution and returns the path unchanged where the resolution yields no root: no project
  above the location, or a location that is not on a file system drive. A lookup costs about
  0.25 to 0.4 ms per path instead of 0.03 ms (measured over 1000 calls on 5.1 and 7); the
  coverage table asks twice per file.

### Implementation

1. **The root resolution keeps nothing.** `Get-PSScriptBuilderProjectRoot` returns the set root,
   otherwise searches upward and returns what it finds without storing it, and throws as before
   when there is none. Its verbose line "Auto-discovered project root" is removed there: the
   build side asks several times within one call, so the line would repeat. The nine commands of
   step 4 each write one verbose line naming the root they work on. The build commands write no
   such line until RFC 0032 gives them one place to determine the root.
2. **`PSScriptBuilderConfiguration` is decoupled from global state**, as described under "What a
   command determines": the six static members, both constructors and `Initialize()` go,
   `FromProjectRoot` loads, and the two new properties are added.
3. **Options.** The constructors of the options classes take the root, and the base constructor
   hands it to `ValidateOptions()`. The root is not stored in the options: a class property,
   also a hidden one, appears in `ConvertTo-Json` and `Export-Clixml` (measured on 5.1 and 7),
   and the objects are returned by `Get-PSScriptBuilderConfiguration`.
4. **Release management takes the configuration.** The orchestrator has a single constructor
   taking the configuration and passes its root to the bump files processor. The eight release cmdlets
   and `Get-PSScriptBuilderConfiguration` take two lines: get the root, load the configuration.
   The tests hand the configuration to the constructor instead of placing it with `Set()`.
5. **Paths**, as described under "Who resolves a path": `GetRootedPath`, the loader, the two
   options classes, the bump files processor.
6. **The unused methods are removed** in commits of their own, with their tests: `Exists()` and
   `Exists(path)` of both file managers, `Save(data)` and `Save(path, data)` of the bump
   configuration file manager.
7. **The display of a path asks the resolution** instead of reading the stored root.
8. **`New-PSScriptBuilderConfiguration` warns** before it writes into a set root that the
   current location lies outside of (contract item 5). The two paths are compared as the
   module compares paths elsewhere, by letter case where the platform distinguishes it.
9. **A test guards what this RFC removes.** It parses `src` based on the AST, so that help text
   and comments do not count, and asserts that nothing below `src/Classes/Configuration` and
   `src/Classes/ReleaseManagement` reads the project root of the session — through
   `GetProjectRootedPath`, a call of `Get-PSScriptBuilderProjectRoot` or the variable
   `$Global:PSScriptBuilderProjectRoot` —, that the variable is written only in
   `Set-PSScriptBuilderProjectRoot`, and that `PSScriptBuilderConfiguration` declares no
   static property. A directory without source files and a file that cannot be parsed fail
   the test, so that it cannot pass by finding nothing to read.
10. **Documentation and help.** `docs/troubleshooting.md` loses the entry "Known issue: release
    management uses the first project of the session". The pages and the help of
    `Get-PSScriptBuilderConfiguration` and `New-PSScriptBuilderConfiguration` and
    `docs/guides/configuration.md` describe the two new properties, the warning, and that the
    search runs at every call. Every other help text, comment and page that a step makes
    untrue is corrected in that step, found by searching for what the step removes or changes.
11. **Changelog.** A `Fixed` entry that names every situation that behaves differently — a
    command after leaving the project fails instead of working on the project left, a build
    after a change of location resolves the paths it is given against the project of the
    location, `$Global:PSScriptBuilderProjectRoot` stays empty after auto-discovery — and what
    to check: whoever ran release commands for more than one project in one session compares,
    in every project, the version in the release data file with the versions in the bump files;
    whoever ran `New-PSScriptBuilderConfiguration -Force` after a change of directory checks
    whether another project's configuration stands at the defaults. An `Added` entry for the
    two new properties, a `Changed` entry for the warning, and a `Changed` entry for step 12.
12. **A collector binds its paths when it is created.** `New-PSScriptBuilderCollector` resolves
    `-IncludePath`, `-IncludeFile` and `-ExcludePath` when it is called and stores full paths.
    The base stays the project root in the 1.x line. A collector stores its paths as given
    today and resolves them at every collection; 1.4.0 hides that because the discovered root
    is kept, and without this step the same collector would read another project's sources
    after a change of location. A relative value assigned directly to a path property is still
    resolved when collecting, and the Type Reference says so.

### Order of the work

The steps describe the result, not the order. The work adds the new members first, switches
their users and the tests, and removes the old members last, so that the suite passes after
every commit. Two dependencies are fixed: the options classes take the root before
`FromProjectRoot` can be added, because it creates them; and the display asks the resolution
(step 7) before the resolution stops storing what it discovers (step 1), because the display
would show absolute paths in between. The collector binds its paths (step 12) before step 1 as
well.

## Backwards Compatibility

- **The project is determined at every call.** Five situations behave differently, each
  measured on 1.4.0 and with the fix:
  - *Leaving the project after auto-discovery fails* for a command that needs the project,
    with "No 'psscriptbuilder.config.json' found in '…' or any parent directory. Run from your
    project directory or call Set-PSScriptBuilderProjectRoot first." instead of working on the
    project left. From a location on another provider's drive, such as `HKCU:`, it fails with
    the `ArgumentException` of RFC 0028.
  - *Moving into another project works on that project.* For the build this holds for the
    paths the build call is given; a collector keeps the project it was created in. That also
    holds for a project inside another project's directory: after a command in A, a query in
    `A\N` returned A's version on 1.4.0 and returns N's with the fix.
  - *After `Set-PSScriptBuilderProjectRoot` to another project, the release cmdlets work on
    that project.*
  - *A change to `psscriptbuilder.config.json` applies from the next call.* The release
    cmdlets kept the configuration of their first call until the session ended.
  - *`New-PSScriptBuilderConfiguration` without `-Path` after auto-discovery writes into the
    current location*, not into the project discovered before. Its rule is unchanged: `-Path`,
    otherwise the set root, otherwise the current location.
- **A collector from `New-PSScriptBuilderCollector` holds full paths.** `IncludePaths`,
  `IncludeFiles` and `ExcludePaths` show them. Whoever sets another root between creating a
  collector and collecting gets the project of the moment of creation. A collector created in
  A and built in B with a relative template and output builds A's sources into B's output;
  1.4.0 fails there, because it looks for B's template in A. A relative pattern in
  `-IncludeFile` fails on Windows PowerShell 5.1 when the collector is created instead of when
  it collects; the failure itself is the subject of RFC 0030.
- **`$Global:PSScriptBuilderProjectRoot` stays empty after auto-discovery.** A script that
  reads it gets `$null` unless the root was set explicitly.
- **`New-PSScriptBuilderConfiguration` writes a warning** when it is called without `-Path` and
  the current location lies outside the set root. With `-WarningAction Stop`, or with
  `$WarningPreference = 'Stop'` in the global scope, the call now fails before anything is
  written.
- **`Get-PSScriptBuilderConfiguration` returns two more properties**, `ProjectRoot` and
  `ConfigFilePath`. The object then has five properties instead of three, so PowerShell shows
  it as a list where it showed a table.
- **Verbose output.** The line "Auto-discovered project root" is gone. The eight release
  cmdlets and `Get-PSScriptBuilderConfiguration` write one line naming the root at every call;
  the other commands write none.
- **Members of internal classes are gone or changed.** `Load()`, `Set()`, `Reset()`,
  `GetCurrent()`, `Initialize()` and both constructors of `PSScriptBuilderConfiguration`; the
  constructors of the orchestrator, of the two options classes and of the bump files processor
  and the loader's methods take other arguments; `Exists` and `Save` of the file managers
  (step 6). A script reaches the static members when it loads the module with `using module`,
  and `Initialize()` on the object `Get-PSScriptBuilderConfiguration` returns. A call then
  fails with PowerShell's own message — "does not contain a method named '…'" or "Cannot find
  an overload for "new"" — which names no replacement. No page of the documentation names
  these members, so the changelog does not either. One capability is lost with them: with
  `using module`, `Set()` made the release cmdlets work with a configuration file of another
  name (measured on 1.4.0). `Reset()` in a script's own tests needs no successor: nothing is
  kept across calls.
- **Every lookup searches again where no root is set.** A release cmdlet takes some 3 to 5 ms
  longer per call; a displayed path costs 0.25 to 0.4 ms instead of 0.03 ms. Collecting 600
  files showed no difference outside the spread of the runs.
- **Unchanged:** an explicitly set root applies for the session and comes before the search;
  `Import-Module -Force` clears it; a command given only absolute paths needs no project; the
  base of a relative path; what an empty path in the configuration means.

## Rationale and Alternatives

**Why the singleton is a design error, not a bug.** It is a cache derived from the project root
with no tie to the root, and nothing in the module ever discards it. It gives global access to
a dependency through static members, which van Deursen and Seemann treat as an anti-pattern
under the name Ambient Context (*Dependency Injection Principles, Practices, and Patterns*,
section 5.3). Only release management used it; `Get-PSScriptBuilderConfiguration` read the file
at every call. So the same file applied for different lengths of time depending on the cmdlet,
which is finding 3.

**Why an explicit root may outlive the call and a discovered one may not.** An explicitly set
root is an *input* to the resolution: declared by the user and read at every call.
Auto-discovery is its *output*. Both were stored in `$Global:PSScriptBuilderProjectRoot`, so
the resolution wrote its result into its own input, and the second call replayed the first
instead of resolving. Finding 4 is that replay; finding 5 is the replay reaching a command that
asked a different question. An output must not outlive its call. An input that applies to
every later call is stored state as well, and finding 7 is its price; this RFC leaves it for
the 1.x line, and RFC 0031 removes it in 2.0.0.

**Partial freshness is worse than staleness.** Finding 2 mixed values resolved at two different
times: A's version, read through the configuration kept from A, written into B's file, whose
path was resolved against the root set afterwards. Where everything was stale, after
`Set-Location`, the wrong project was changed, but each project stayed consistent in itself
(finding 4). This is the argument against a cache with invalidation rules: such a rule would
have to guarantee the completeness of *all* derived values, and that proof would have to be
redone with every change. Reading the configuration per call needs no such proof.

**No cache instead of a cache tied to the location.** A cache from location to root would need
a rule for when to discard it, and it would miss a configuration created at the location or
between it and the cached root. What doing without costs is measured on 1.4.0 and the
prototype. Loading the configuration takes 4.3 ms on Windows PowerShell 5.1 and 2.6 ms on
PowerShell 7, against about 0.01 ms for the kept instance; it falls on the eight release
cmdlets, because `Get-PSScriptBuilderConfiguration` pays it already. Searching the root four
levels below the project takes 0.34 and 0.26 ms against 0.07 and 0.03 ms with a set root. End
to end, `Get-PSScriptBuilderReleaseData` took 10.3 instead of 4.9 ms on 5.1 and 7.2 instead of
4.7 ms on 7; the prototype still searches once for each configured path, which the design does
not. Collecting 600 files with three exclude paths showed no difference outside the spread of
the runs, 3.6 to 5.7 s.

**How other tools decide.**

| Tool | Finds its project by | Source |
|---|---|---|
| git | "repository discovery that tries to find a directory with ".git" subdirectory" | git(1), `--git-dir` |
| cargo | "searches for the `Cargo.toml` file in the current directory or any parent directory" | cargo-build(1), `--manifest-path` |
| npm | "the closest parent directory to contain a `package.json` file or `node_modules` directory" | npm-prefix |
| Invoke-Build | "the full path of the build script directory, by default"; "`$BuildRoot` cannot be changed during the build" | Invoke-Build, Special Variables |

Each of them determines the project anew at every run. The three command-line tools cannot do
otherwise, since every call is a process of its own. Invoke-Build runs inside a PowerShell
session as this module does, and fixes its root for one build. None carries a project found
for one run into the next, which is what contract items 1 and 3 give this module.

**The configuration is what travels, not a context object.** The root and the path of the
configuration file become properties of the configuration instead of fields of a wrapper
around it. Pester does the same with the paths to run: `Run.Path` is a setting of the object
that `New-PesterConfiguration` creates, not a value beside it.

**When a context object would be justified.** The context types looked at carry more than
settings. ASP.NET Core's `HttpContext` "encapsulates all information about an individual HTTP
request and response", with the request, the response and the user. Go's `context` "carries
deadlines, cancellation signals, and other request-scoped values", and its documentation rules
out the other use: "Use context Values only for request-scoped data that transits processes and
APIs, not for passing optional parameters to functions." The criterion derived from these: a
context earns its place when more than one *kind* of thing has to travel, settings plus a
service or a signal. Here one thing travels, the configuration. The candidate that would
change that is known: warnings raised inside class methods do not reach `-WarningVariable`
(`docs/limitations.md`), and returning them to the cmdlet would need a sink. That is a
service, not a setting, and not a subject of this RFC.

**Four RFCs, and the fix first.** An earlier draft did everything in one release: the fix, the
interface to the project root and one base for every path. Its argument was that a split leaves
two ways to root a path side by side. That price is real and is paid: until 2.0.0,
`GetProjectRootedPath` remains in six classes and ten cmdlets, and the boundary to the part
this RFC converts is held by a test (step 9), not by the code. What outweighs it:

- The defect writes wrong data without a message and has shipped since v1.0.0. The fix can be
  separated from the rest: a prototype that only stopped the two caches removed every measured
  effect of findings 1 to 5. Nothing forces the fix to wait for an interface and a change of
  base.
- A small change is "less likely to introduce bugs" and "simpler to roll back" (Google
  Engineering Practices, "Small CLs").
- Restructuring is a step of its own: "It's usually best to do refactorings in a separate CL
  from feature changes or bug fixes" (same source). The rebuild of the build side prepares the
  change of base — "make the change easy, then make the easy change" (Beck, quoted by Fowler,
  "Preparatory Refactoring") — and belongs to the RFC that makes that change.

**The default of `New-PSScriptBuilderConfiguration` stays, with a warning.** Without `-Path`
the cmdlet writes into the set root, as its page documents. With the root set to A and the
location in C, `-Force` therefore overwrites A's configuration (finding 7). Changing where a
command writes is a backward incompatible change, which belongs in a major version (SemVer,
item 8), and 2.0.0 removes the set root and the question with it. Until then the cmdlet
warns. A warning suits this command: no generated script and no example calls it, so the one
who reads the warning is the one who typed the command. It does not prevent the write unless
warnings stop the call.

**A collector binds its paths when it is created.** An object that is used later keeps the
place it was given: a `FileInfo`, the result of `Get-Item` and that of `Resolve-Path` still
point to the original file after a change of location (measured on 5.1 and 7). .NET: "Relative
paths are dangerous in multithreaded applications … because the current directory is a
per-process setting." Gradle's `file()` turns a text, a file and a path into "an absolute
`File` object". The step belongs to this RFC because this RFC exposes the late resolution:
measured with the watcher, 1.4.0 keeps building A after a change of location in a callback,
and the fix without step 12 builds B. A relative value assigned to a path property is not
rejected in the 1.x line (.NET library change rules: "DISALLOWED: Decreasing the range of
accepted values for a property or parameter"; `FileSystemWatcher.Path` accepts a relative
value and resolves it on use).

**Considered and rejected:**

- **Reset the singleton in `Set-PSScriptBuilderProjectRoot`:** covers one of the routes only.
  A change of location (finding 4) and a change of the configuration file (finding 3) call
  no such command, so the kept configuration would stay.
- **Keep both caches and discard them by rule:** needs the proof of completeness that reading
  per call makes unnecessary — see "Partial freshness is worse than staleness" and "No cache
  instead of a cache tied to the location".
- **A context type holding the root, the configuration file and the configuration:** the
  configuration already carries its root, so a wrapper prevents no mismatch — see "When a
  context object would be justified".
- **One helper with an optional root instead of a second helper:** `GetProjectRootedPath`
  would then look the root up or take it, depending on the call, and the test of step 9 could
  not tell a converted call from an unconverted one. Two names make the boundary countable.
- **`FromFile`, loading a configuration from a file path:** no cmdlet has a parameter to name
  such a file, so nothing would call it.
- **Remove the set root in this RFC:** `Set-PSScriptBuilderProjectRoot` is the first statement
  of every generated build and release script and stands in 30 example files; removing it is
  a backward incompatible change and waits for 2.0.0.
- **Change the default of `New-PSScriptBuilderConfiguration` in this RFC:** see "The default of
  `New-PSScriptBuilderConfiguration` stays, with a warning".
- **Warn in every command when the location lies outside the set root:** a generated script
  sets the root to its own directory, so started from anywhere else, each of its commands
  would warn although nothing is wrong.
- **Keep the verbose line in the root resolution:** the build side asks several times within
  one call, so a small build with three collectors wrote the line eight times instead of once.

## Scope

**In scope:** what the implementation steps name, with its tests, help and documentation; the
changelog; this RFC and what refers to it in `internal/rfc/README.md`, RFC 0030 and
`internal/findings.md`.

**Out of scope:**

- The interface to the project root — `-ProjectRoot`, a public query, the deprecation and
  removal of the set root: RFC 0031.
- The base of a relative path, and with it the build side, which keeps
  `GetProjectRootedPath`: RFC 0032.
- What an empty path in the configuration means: RFC 0033.
- A build that reads the configuration when one exists: RFC 0034.
- `-UpdateGitDetails` asking Git in the current location: recorded in `internal/findings.md`.
- Provider cmdlets that read a path as a wildcard pattern: RFC 0030.

## Relationship to Other RFCs

**The three RFCs split out of this one.** The interface to the project root (RFC 0031) and the
base of a relative path (RFC 0032) both build on this RFC; what an empty path in the
configuration means (RFC 0033) is independent of it.

**RFC 0025.** Warnings written inside class methods do not reach `-WarningVariable`. The
warning of `New-PSScriptBuilderConfiguration` is written by the cmdlet and reaches it.

**RFC 0026.** Its transactions are unchanged. This RFC changes where their paths come from:
from the configuration of the call.

**RFC 0028.** The root search starts from the PowerShell location as RFC 0028 resolves it. Its
error for a location on another provider's drive now appears whenever no root is set, not
only when none had been discovered before.

**RFC 0030.** Neither RFC depends on the other. RFC 0030 describes an earlier state of this
one, in which `GetProjectRootedPath` is deleted; those passages are corrected when the split
is entered.

**RFC 0034** lets the build read the configuration. It needs this RFC first, because the
release cmdlets take the configuration from a cache today.

**`internal/release-management-config-bypass-planning.md`** asks for a way to run release
management without the configuration file and names `Set()` as the only override so far. This
RFC removes `Set()` and gives the orchestrator a constructor that takes the configuration. A
cmdlet parameter that uses it remains a decision of its own.

## Test Plan

**The invariant, end to end and without resetting anything.** Two projects in one session,
with one test for each finding:

- Switched with `Set-PSScriptBuilderProjectRoot`: the release data and the bump files of the
  second project change, the first project stays as it is (findings 1 and 2). All paths of
  one call follow one configuration, shown on the bump files, not only on the data file.
- Switched with `Set-Location` after auto-discovery: the release cmdlets and the build work on
  the second project (finding 4).
- A configuration changed between two calls applies at the second (finding 3).
- `New-PSScriptBuilderConfiguration` after auto-discovery and a change of location writes into
  the current location and leaves the other configuration unchanged (finding 5).
- Leaving the project after auto-discovery fails, also from another provider's drive, and
  `$Global:PSScriptBuilderProjectRoot` stays empty.
- In a project inside another project's directory, the nearest configuration applies.

**The parts.** The root resolution: the set root before the search, the error that names the
remedy, nothing written. The configuration: every configured path absolute and resolved
against the root, the two new properties, a missing and an invalid file. The
new members with empty, null and already rooted input.

**The collector.** Created in one project and collected after a change of location into
another project, into a directory without a project and into a subdirectory; after another
root was set; collected twice with a change of location in between; the watcher with a
callback that changes the location. In each case it collects the project it was created in. A
relative value assigned to a path property is resolved when collecting.

**The warning.** None in the set root, below it, with `-Path` and without a set root. One
outside it: in an unrelated directory, in the parent, in a sibling whose name starts with the
root's name, on another provider's drive, and in a directory that differs by letter case
where the platform distinguishes it. The file is still written into the set root. The
warning reaches `-WarningVariable`; with `-WarningAction Stop` and with `-WhatIf` nothing is
written.

**What stays.** A set root applies for the session (finding 7). A command given only absolute
paths runs outside any project. The display of a path is the same as in 1.4.0.

**The guard test** of step 9.

**The end-to-end tests are shown to find the defect.** They are run against the unchanged
code and have to fail there. A test under "What stays" passes there, and says so. The defect
went undetected since v1.0.0 because the test fixtures reset the state it consisted of, so
this step is not optional.

**Before the release.** The suite on Windows PowerShell 5.1 and PowerShell 7 on Windows, and
on Linux as a normal user and as root. macOS runs in the GitHub workflow only.

## Unresolved Questions

None for the design. Whether the release is a patch or a minor release is decided when the
work is done and verified, and is recorded in `internal/rfc/README.md`, not here.

## Revision Log

- 2026-12-04 — Implemented. The suite passes on Windows PowerShell 5.1, on PowerShell 7 and on
  Linux, there also as root.
- 2026-12-04 — The guard test of step 9 covers every way to the project root of the session,
  not only `GetProjectRootedPath`: a direct call of `Get-PSScriptBuilderProjectRoot` or a read
  of the variable below the two directories would be the same defect. It also fails where it
  would have nothing to read. Measured: against the sources of v1.4.0 every rule fails.
- 2026-12-04 — `ResolvePath` is dropped from the configuration. It forwarded one call and had
  one caller, the bump files processor, which received the whole configuration to use its
  root. The processor takes the root instead, handed over by the orchestrator from the
  configuration of the call. Measured: 27 spellings of a bump file path and 13 sequences of
  commands behave as with `ResolvePath`.
- 2026-12-03 — This RFC was narrowed to the fix. The draft had grown to cover four
  subjects; three now have RFCs of their own: the interface to the project root (RFC 0031),
  the base of a relative path (RFC 0032), and what an empty path in the configuration means
  (RFC 0033). What stays here is the invariant and the removal of the two pieces of state
  that broke it. Decided with the split:
  - The target is no stored project state at all. The set root and its variable are removed
    in 2.0.0 by RFC 0031, and `Clear-PSScriptBuilderProjectRoot` is not introduced.
  - The fix comes first and alone, which reverses "One release, not two". The price is that
    `GetProjectRootedPath` stays for the build side until the base of a path changes; the new
    helper beside it is `GetRootedPath`.
  - `FromFile` is dropped: no cmdlet could name a configuration file.
  - `New-PSScriptBuilderConfiguration` keeps its default and warns when the current location
    lies outside the set root.
  - A collector binds its paths when it is created (step 12). The late resolution was found
    while RFC 0032 was drafted; this RFC would have exposed it.
  - Findings 1 to 5 and 7 were measured again on the released 1.4.0, and the cost figures are
    new. Findings 8 and 9 moved to the RFCs that resolve them.
  - Clearer failures when a directory cannot be created are no longer part of an RFC; they
    are recorded in `internal/findings.md`.
  The earlier entries of this log describe the wider draft and keep their wording.
- 2026-11-28 — 1.4.0 was released on 2026-11-27 without this RFC. The text no longer names the
  release that carries the compatible part and calls it "the minor release"; `README.md` states
  the target. 2.0.0 stays named, since the breaking part can only ship in a major release. The
  earlier entries of this log keep "1.4.0", as they record what was decided at the time.
- 2026-11-15 — The per-call-site proof that step 10 asked for was carried out, and it changed the
  step. Each of the calls in the six build-side classes was traced, and they are not alike:
  - **Eleven are a second resolution and go.** For `PSScriptBuilderBackupManager` this was measured
    rather than argued: `CreateBackup` has one caller in `src`, and with relative input both values
    arrive rooted, because the cmdlet resolves before the orchestrator exists. Lines 108, 109 and
    155 sit in `RestoreBackup` and `HasBackup`, which have no caller in `src` at all — what to do
    with those two is still open.
  - **Three are the only resolution.** The collector receives relative values even on the
    documented path, because `New-PSScriptBuilderCollector` resolves them to validate them and
    stores what the caller wrote. Deleting those three would break every relative `-IncludePath`,
    `-ExcludePath` and `-IncludeFile`.
  - **The count was wrong:** fourteen calls, not fifteen.
  The collector turned out to be a case the plan did not have: an object the caller holds between
  two commands, not a class that lives inside one call. It has its own section now. Measured, the
  same collector object serves project A and then B, because it resolves when it collects — storing
  absolute paths instead would tie it to the project it was created in, which is finding 1 in a new
  place. Its signatures therefore stay as they are; what changes is that the root is fetched once
  per collection instead of inside the loops, and step 12 names the collector as its one exception
  instead of pretending the rule has none.

  Two further corrections:
  - **`GetRootedPath([string] $path, [string] $projectRoot)` is named.** Step 10 deleted
    `GetProjectRootedPath` without saying what the eleven cmdlets of step 9 should resolve with;
    without a named method each of them would carry the same four lines, which is the defect step 10
    removes elsewhere.
  - **Nothing is justified by being documented any more.** Four justifications rested on it — why
    the base stays until 2.0.0, why the base change needs a major, why the members of a class may go
    without stubs, and the declaration of the public API itself. They now rest on behavior and on
    what the module exports: a sentence in a guide must not decide what is frozen. The declaration
    draws its line at the exported commands and the properties of what they return; class methods
    are outside it, which is what permits the rework in step 2. Earlier revision-log entries are
    left as they were, because they record what was decided at the time.

  The `op_Addition` defect found while tracing — `-ExcludePath` leaving exactly one file together
  with an `-IncludeFile` breaks the build on both versions — went into RFC 0030, which rewrites that
  method anyway.

  Measured on the same day, and entered where they belong:
  - **The load cost.** A configuration load takes 4.2 ms on 5.1 and 4.9 ms on 7.6.10, a cache hit
    0.10 and 0.06 ms. It falls on the eight release cmdlets only, because
    `Get-PSScriptBuilderConfiguration` calls the constructor and therefore pays it already today;
    example 12 grows by some 8 to 10 ms. The watcher does not pay per event.
  - **Finding 3 has a second half.** While the release cmdlets write the file from the first load,
    `Get-PSScriptBuilderConfiguration` reports the new path — the query confirms a change that does
    not apply. That turns the finding from ineffective into misleading.
  - **The examples.** All seventeen measured: one file, three lines, and only when started from
    outside its own folder. The remaining sixteen already pass absolute paths.
  - Four counts and headings were corrected on the way: the members step 2 removes are six plus two
    constructors rather than five, one sentence still said ten cmdlets instead of eleven, the test
    plan did not know the collector exception, and two headings claimed that no class resolves a
    path at all.
- 2026-11-14 — Every finding re-measured, this time on both versions, after PowerShell 7.6.10 was
  installed from the MSI. Twenty-one checks with expected values fixed in advance — four for
  finding 1, six for finding 2, one for 3, two for 4, three for 5, one for 7, two for 8 and two for
  9 — confirmed all nine findings, and 5.1 and 7 behaved identically in every one. Finding 5 is the
  one worth naming again: in an empty directory, `New-PSScriptBuilderConfiguration -Force` resets
  the *other* project''s configuration to the defaults and creates none where it was called.
  Two corrections came out of the pass:
  - **Finding 9 named ten cmdlets; it is eleven.** `Get-PSScriptBuilderTemplateAnalysis` resolves a
    relative path against the project root as well, and says so in its own help. The other ten were
    checked one by one, and there are no further ones.
  - **The measurement basis was wrong.** The document claimed all findings were measured on 5.1 and
    7 while listing the PowerShell 7 verification as outstanding in two other places; PowerShell 7
    was not installed at the time. That verification is now done, including the five class behaviors
    the design decisions rest on: an overridden method called from a base constructor runs before
    the derived body, a property stays writable from outside, the comparison with a string is
    asymmetric, `-is [string]` is false, and `ConvertTo-Json` writes the enum as a number — all of
    it identical on both versions. What remains unmeasured is the load cost, which the test plan
    now states as a task rather than as a result.
- 2026-11-10 — Contract item 7 now says what 2.0.0 removes: the variable, not the session root,
  which goes on applying for the session, held inside the module and reachable only through the
  three cmdlets. Without that sentence a reader could conclude the session root disappears with the
  variable, and `Clear-PSScriptBuilderProjectRoot` would rest on an unstated assumption; the
  mechanism that holds it stays a decision of that release. Items 2, 4 and 7, each of which carried
  several statements in one paragraph, are now written as bullets, the way the implementation steps
  already are.
- 2026-11-11 — RFC 0030 is written, and measuring its findings corrected a claim this document
  carried: a build in a directory such as `App[1]` does not simply succeed with empty output. The
  arrangement decides — without a matching neighbour it fails with "Path not found"; with one and a
  bracketed output path it writes the file and fails reading it back; only with a matching
  neighbour and an unbracketed output path does it run to the end, and then it warns and marks the
  gap in the output. The relationship section is corrected accordingly: that defect is not of the
  same failure class as this RFC's findings, which are silent. The placement of RFC 0030 on the 1.x
  line is unaffected, because it rests on reachability and on SemVer, not on severity.
- 2026-11-10 — The warning in 1.4.0 is dropped, and the release plan is recorded. The argument that
  had carried the warning turned out to be wrong: a warning is not "the only channel that reaches a
  CI script", because a warning in a CI log is read no better than a changelog. This module runs
  unattended, so what protects that user is the version number they can pin before the change —
  SemVer's own instrument, and what `dotnet`, npm and Terraform rely on for path and output
  changes. Git's `push.default` remains the counter-example and marks where a warning pays: an
  interactive tool. 1.4.0 therefore changes nothing about the base and says nothing in the code;
  the `Deprecated` entry is the notice, and 2.0.0's `Changed` entry plus a migration note carry the
  change. Contract item 2 loses the warning and the exception for a path resolved against two
  bases, and the transition section now states what had been implicit: after 1.4.0 the contract
  holds except for item 2's caller-path half.

  With the warning gone, nothing couples the two releases, and the plan is: 1.4.0 the compatible
  fixes, 2.0.0 only what breaks. RFC 0030 moves to the 1.x line, because RFC 0028 made the same
  change for one cmdlet and this release ships it as a `Fixed` entry — the same defect cannot be a
  fix in one release and a breaking change in the next, and a user pinned to `1.*` would otherwise
  never receive a fix for a build that succeeds with empty output. That also settles the order
  between the two documents.
- 2026-11-10 — The last two open points are decided, and `Unresolved Questions` is empty. Both are
  validation defects found while specifying this change, and one rule settled them: a defect stays
  here when it is fixed in a file this release rewrites anyway and needs no measurement or release
  of its own. The empty configuration option stays on substance as well — measured, the validator
  checks presence and type and never emptiness, and `Path.Combine(root, '')` returns the root, so
  with no `backupPath` configured `-BackupPath $config.Build.BackupPath -EnableBackup` scatters
  backups into the project directory: a silent wrong write, the failure class of this whole RFC.
  The unclear directory failure rides along on the open file alone, which is stated as such.
  `EnsureDirectoryExists` gets both a check that rejects a path that is a file and a wrapped
  `CreateDirectory`; the second was first argued *against*, on the grounds that wrapping would
  hide the cause, until the code showed the opposite — the module's 83 catch blocks name the
  operation and append the original text, so wrapping is the house pattern and covers the cases a
  pre-check cannot reach. Both defects get their own `Fixed` entry.
- 2026-11-10 — Decided: every removed member of `PSScriptBuilderConfiguration` goes without a
  transitional stub, and the changelog names none of them. What settled it was a gap found while
  checking: SemVer requires a project to declare its public API (item 1, "MUST"), and this one never
  has — `RELEASING.md` names breaking changes without saying what they break, which is why the
  question had no project-sanctioned answer and kept being re-argued. The declaration is therefore
  part of this release (step 13): the exported commands with their parameters, outputs and
  documented behavior, plus the documented members of the types they return; the rest of the class
  surface is visible only because PowerShell cannot hide it. That one rule answers three questions
  at once — no stubs, no changelog entries for class members, and the rework of the configuration
  class is permitted, because its factory methods are not documented members. Because the
  declaration narrows what users could assume since 1.0.0, it is announced in the changelog as a
  rule, without naming members. Rejected on the way: throwing stubs for `new($path)` and `Reset()`
  — a throw in a minor release is itself a break, which is what SemVer reserves for a major, so the
  shape contradicted the premise that the members were never public; and a `-Path` parameter on
  `Get-PSScriptBuilderConfiguration`, which no command could consume and whose realistic purpose
  `-ProjectRoot` already serves.
- 2026-11-09 — Decided: `Clear-PSScriptBuilderProjectRoot` ships in 1.4.0, and contract item 7 now
  names asking, setting and removing as the interface. Its justification does not depend on where
  the root is stored — only on `Set-PSScriptBuilderProjectRoot` existing and on there being a way
  back without ending the session, both of which the contract settles; whoever offers setting offers
  removing (`Clear-AzContext`, `kubectl config unset current-context`,
  `gh repo set-default --unset`). Today a user can write `$null` into the deprecated variable
  instead, which cannot be the documented answer in the release that deprecates it. Also recorded
  here: the storage that replaces the global variable in 2.0.0 is **not** decided by this RFC — a
  module-scoped variable is the obvious candidate, and the reason the variable had to be global
  disappears with this fix, since no class reads a root any more (`PSScriptAnalyzerSettings.psd1`
  records that class methods in 5.1 cannot read `$script:` variables). What two loaded module
  versions in one session would then see is unmeasured and belongs to that decision.
- 2026-11-09 — Decided: `-ProjectRoot` ships in 1.4.0, on the eight release cmdlets,
  `Get-PSScriptBuilderConfiguration` and the root query. It is the first input of the precedence
  rule, which contract item 3 now names in order, and `RootSource` has three reachable values
  instead of two. Two facts carried the decision: the release is already a mixed one — its
  unreleased changelog holds two added entries, three changed and thirteen fixed, and RFC 0026
  records that the
  version is a minor *because* of added features — so "a fix release carries only the fix" no longer
  applies; and those nine commands and their nine pages are rewritten in this release anyway, so
  adding the parameter later would open the same files twice. `New-PSScriptBuilderConfiguration`
  keeps `-Path` with no alias: it answers where a project is created, not which one is worked on,
  and an alias would blur the distinction finding 5 is about.
- 2026-11-09 — Decided: 1.4.0 removes `GetProjectRootedPath` together with the fifteen second
  resolutions in six classes. It was not a free choice — the architecture test of the same release
  forbids the implicit resolution, so the function and its callers go together, and keeping them
  would restore the two-pattern state the one-release decision removed. The open question is gone;
  what it contained — the per-call-site proof that each path is already absolute, with the five
  calls in `PSScriptBuilderBackupManager` and `PSScriptBuilderCollectorBase` line 272 named as the
  untraced ones — now stands in step 10, where the work is described.
- 2026-11-09 — Implementation choices are no longer stated as decisions. Step 7 now names only the
  goal — `$Global:PSScriptBuilderProjectRoot` is read in one place, so replacing its storage in
  2.0.0 touches one file (Feathers: Encapsulate Global References) — and leaves the form open: a
  private accessor, a named resolution for the second question, or both. Measured for the record:
  after the fix two places read the variable, this cmdlet and the root resolution, so a named
  resolution alone would not reach the goal, which an earlier wording claimed. The architecture
  test's rule names that one place instead of two cmdlet definitions, and the scope lists the
  encapsulated read instead of a function name.
- 2026-11-09 — Every new element was audited with one question: what does it buy, what is lost
  without it. **The context type is dropped.** The configuration already carries the root it was
  loaded from, so a wrapper around root and configuration prevents no mismatch, and its two extra
  values are read by no class; a command passes the configuration, and `ProjectRoot` and
  `ConfigFilePath` on it are self-description, the way `PathInfo` knows its provider.
  `Resolve-PSScriptBuilderProjectContext` goes with it, having nothing left to assemble — a command
  that needs settings takes two steps instead of three. The criterion for ever introducing a context
  is written down in the Rationale: more than one *kind* of thing has to travel, settings plus a
  service or a sink, with the sink for warnings raised inside classes as the one known candidate.
  **`Get-PSScriptBuilderProjectRoot` returns a `PSScriptBuilderProjectInfo`** holding `Root`,
  `RootSource` and `ConfigFilePath`, with `ToString()` giving the path: the `…Info` suffix is the
  established name for a descriptor with several facets, and `Get-` returning a `…Info` type is the
  PowerShell standard. A plain string was rejected — the provenance decides the remedy, a set root
  is cleared while a discovered one means the wrong directory, and a return type cannot be widened
  later without a break. The second query cmdlet is dropped: Az has one `Get-AzContext`, not two.
  Measured on 5.1 and recorded for the help: the comparison is asymmetric, `-is [string]` is false,
  and `ConvertTo-Json` writes the enum as a number. Verification on PowerShell 7 is deferred and
  still required before implementation.
- 2026-11-09 — The last two contradictions are closed by wording rather than by a decision. The rule
  for path bases now carries its own date: a caller's path is resolved against the PowerShell
  location from 2.0.0 on, and keeps the project root until then, with the warning where the two
  differ. "No path is resolved twice" became "no path is resolved against two bases", with the
  transition warning named as the single exception that is removed in 2.0.0. Splitting the base
  change into its own RFC is therefore no longer a prerequisite for a consistent document, and the
  question is gone; what is left of it is the one practical item of when the fifteen redundant
  resolutions in six classes are deleted.
- 2026-11-08 — Six contradictions in the text corrected, none of which needed a decision: the
  invariant now says "at most one project" and "every path that comes from the project", because a
  command with only absolute paths needs no project at all; the diagram gives the bump configuration
  its own line, since its paths become absolute when a bump runs and not when the configuration is
  read; "every path in the configuration is absolute" is limited to the paths that are set, as an
  optional one stays empty; the build side's behavior test says that the results are unchanged while
  the output gains the warning; the condition for not warning is that the two bases agree or the
  path is absolute, not that the call comes from the project root — verified on
  `examples/12-full-workflow`, with the other examples still to measure; and step 10 and the
  rationale no longer point at each other. Two further contradictions are left standing and marked:
  they exist only because the base change rides in this document, and the decision about that is now
  an open question of its own.
- 2026-11-09 — The second resolution is renamed `Resolve-PSScriptBuilderProjectLocation`. What it
  determines is a place, not a target something is sent to, so the earlier
  `…ProjectDestination` carried a connotation of moving that does not apply. The objection against
  "Location" — that it reads as a synonym for the root of an existing project, next to
  `Get-PSScriptBuilderProjectRoot` — does not hold where the name is read: the function is private
  and has one call site, inside `New-PSScriptBuilderConfiguration`, where the surrounding code
  already says that a project is being created. The naming rules for cmdlets (approved verb,
  specific singular noun, Pascal case, module prefix) are met; they govern exported commands, and
  for a private helper the measure is readability at its call site.
- 2026-11-08 — The split over two releases is confirmed and the warning is decided. 1.4.0 carries
  the fix alone, so it reaches the users who pinned themselves to `1.*` — the ones who behaved
  correctly and would otherwise never receive a fix for a silent wrong write that has shipped since
  1.0.0; 2.0.0 carries the base change and the removal of the global variable, where a consumer can
  protect themselves with `-MaximumVersion` or a `#Requires` specification. The warning in 1.4.0
  fires only where the two bases differ, names the parameter, both paths, the version and the step
  that both silences it and is the migration, and warns once per affected parameter per call without
  remembering anything (git's `push.default` and `init.defaultBranch` are the precedent). An opt-in
  switch and a de-duplicating warning are rejected with reasons. The verbose line is decided with
  it: it names the root, its source and the configuration file, the location resolution gets its
  own, and both appear once per command — logging wherever the context is used is rejected, because
  the decision is made once and a line repeated forty times in a build displaces the output that
  carries new information.
- 2026-11-08 — Second full review, against the code and against the document itself. Corrected: it
  is eight release cmdlets, not nine; `Get-PSScriptBuilderProjectRoot` must not read the
  configuration, so the root resolution, the configuration and the context are three layers;
  `GetProjectRelativePath` resolves nothing and becomes `GetDisplayPath`; the architecture test's
  rule covers `src/Classes`, since the resolution itself calls the root cmdlet; `RootSource` has two
  reachable values while `-ProjectRoot` is open; the removal of the two static members carries a
  pointer to its open question. Added as finding 9: the module resolves a caller's relative path
  against the project root in ten cmdlets and against the PowerShell location in the two RFC 0028
  touched. Contract item 2 now gives every path one base by its origin — configured paths against
  the project root, the caller's paths against the location — and the documented base change is
  announced with a warning in 1.4.0 and made in 2.0.0. Because the build side reads no configuration
  at all, it resolves its paths at the cmdlet boundary and needs no context; a command given only
  absolute paths keeps working without a project.
- 2026-11-08 — Rewritten around the invariant and the project context: the invariant with the table
  of which part each finding violates, the context as a class with a diagnostic `RootSource`, the
  second question as its own resolution and contract item, input against output as the reason for
  the asymmetry, the completeness argument against a cache with invalidation, the proof that each
  new test fails against the old behavior, and the load-cost measurement. The two phases of the
  earlier draft are dropped; the change is one release.
- 2026-11-06 — Detail review of release management: the configuration is bound to its file
  (`FromFile`, `FromProjectRoot`, no I/O in the constructor), the options no longer call virtual
  methods from the base constructor, unused manager methods are removed, empty paths fail
  (finding 8), and literal paths are moved to RFC 0030.
- 2026-11-06 — Draft. Found on 2026-11-05 while measuring RFC 0027, whose probes ran against the
  previous project's configuration.
