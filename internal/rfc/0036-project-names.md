# RFC 0036: Project Names

- **Status:** Implemented (2026-12-05) — written retroactively; the rule was measured before
  it was implemented
- **Type:** Fix and design decision
- **Created:** 2026-12-05
- **Branch:** development

## Summary

`New-PSScriptBuilderProject` did not check `-Name`. A name that is a path wrote outside of
`-Path` and, with `-Force`, replaced files there while reporting success. Other names created
a project that could not be built. The name is now checked before anything is created: it is
refused when it does not work on Windows or on a Unix-like system, with a message that names
every violation and states the rule.

## Motivation

Measured on Windows PowerShell 5.1, PowerShell 7 and Linux, by what lay on disk after the
project was created and its release script had run:

1. **Writing outside of `-Path`.** `-Name '..' -Force` and `-Name '..\..\y' -Force` reported
   success and replaced `psscriptbuilder.config.json` and a source file in a parent directory.
2. **Projects that cannot be built.** A name with `'`, `$`, a backtick, `[` or `]`, on Windows
   a space at the end, on Linux `"`, `*` or `?`: the project is created, its scripts fail.
3. **Raw errors.** Other names failed inside .NET, with messages such as "Could not find a
   part of the path".

## Detailed Design

1. **The rule.** A project name must not contain control characters, line or paragraph
   separators, half of a surrogate pair, any of `" $ ' * / : < > ? [ \ ]` `` ` `` `|` or one of
   the typographic quotation marks U+2018 to U+201E; it must not end with a space or `.`; it
   has at most 64 characters as `String.Length` counts them; it is not a device name reserved
   by Windows, in any letter case, also when an extension follows. Everything else is accepted.
2. **One rule on every platform.** A name that works on Linux only — `: < > |`, a device name,
   a space or dot at the end — is refused there as well, because a project moves between
   systems.
3. **A validator checks the name.** `PSScriptBuilderProjectNameValidator` collects every
   violation and throws one `ArgumentException` that names them all and states the rule. A
   character that cannot be read in a message is named by its code point. The scaffolding
   request stays a data carrier, like the other request classes.
4. **The scaffolder validates before it creates anything.** `Scaffold()` calls the validator
   first, so that a name assigned to the request after its creation is checked as well.

## Rationale and Alternatives

- **Refuse what fails, accept the rest.** The refused characters were found by measurement,
  not by reasoning: every character of the Basic Multilingual Plane was put into the four
  places where a name enters generated text — a single-quoted and a double-quoted PowerShell
  string, a JSON string, a path read for wildcards — and the file system rules were added.
  The typographic quotation marks were found this way.
- **A short list of allowed characters** (letters, digits, `.`, `_`, `-`), as Cargo and npm
  use: rejected. Their names are identifiers or parts of a URL; a project name here is a
  directory name. It would refuse `C#`, `C++` and `App (old)`, which work.
- **Escaping in the generated scripts** instead of refusing: rejected for now. It changes the
  generator in about ten places and still leaves `[` and `]` to RFC 0030.
- **64 characters.** A name works up to 219 characters; from 220 a derived file name exceeds
  255. On Linux the limit counts bytes. 64 is the length that works for every accepted
  character on every platform; 64 three-byte characters were measured on Linux.
- **CWE-22** recommends an allowlist for file names because a list of refused inputs "is likely
  to miss at least one undesirable input". The list here is the result of the complete scan
  above; a test refuses each of its characters, and tests accept names with punctuation,
  symbols and letters outside ASCII.
- **Checking in the constructor of the request:** rejected. The request classes of the module
  carry data and have no methods; rules live in validator classes, called by the class that
  does the work. A check in the constructor would also miss a name assigned afterwards.
- **A second check that the project directory lies below the target:** rejected. With the
  name validated where it is used, no call can reach such a check.

## Scope

`New-PSScriptBuilderProject` only. Names of files inside a project and paths with `[` or `]`
are not touched (RFC 0030).

## Relationship to Other RFCs

- **RFC 0028** resolves `-Path`; this RFC checks `-Name`.
- **RFC 0030** will read paths literally. Whether `[` and `]` can then be accepted in a
  project name is decided there.

## Test Plan

Each refused character on its own; each other part of the rule; names that stay accepted,
among them punctuation, symbols, letters outside the Basic Multilingual Plane and a leading
space; the complete message once; the cmdlet with `..` and `-Force` leaving the files outside
of `-Path` unchanged; the scaffolder refusing a name before anything is created, also a name
assigned after the request was created.

## Unresolved Questions

None.

## Revision Log

- 2026-12-05 — Written retroactively, with the implementation.
