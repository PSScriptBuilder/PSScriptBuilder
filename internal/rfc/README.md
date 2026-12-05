# RFCs

Design documents for PSScriptBuilder: one for each severe or silent-failure bug fix and each
non-obvious design decision (see "RFCs" in [`AGENTS.md`](../../AGENTS.md)). An RFC is written
before the code or retroactively; once implemented, it is the record of the decision.

## Planned work

The order of work and the target release are stated here and nowhere else. An RFC names neither.

| Order | RFC | Status | Target release |
|---|---|---|---|
| 1 | [0029 — The Project Context Per Command Call](0029-project-context-per-command-call.md) | Implemented (2026-12-04) | 1.5.0 |
| 2 | [0036 — Project Names](0036-project-names.md) | Implemented (2026-12-05) | 1.5.0 |
| 3 | [0033 — Empty Configuration Paths](0033-empty-configuration-paths.md) | Draft | 1.x, the minor release after 1.5.0 |
| 4 | [0030 — Paths Read Literally](0030-paths-read-literally.md) | Draft | 1.x, the same minor release |
| 5 | [0031 — Project Root Interface](0031-project-root-interface.md) | Draft | 1.x, the same minor release; its removals in 2.0.0 |
| 6 | [0032 — One Base for Every Path](0032-one-base-for-every-path.md) | Draft | 2.0.0 |
| 7 | [0035 — Cmdlet and Class Names](0035-cmdlet-and-class-names.md) | Draft | 2.0.0 |
| 8 | [0034 — The Build Reads the Configuration](0034-build-reads-the-configuration.md) | Draft | 2.0.0 |

## Statuses

| Status | Meaning |
|---|---|
| `Draft` | Being worked out; nothing is decided |
| `Accepted` | Decided, not yet implemented |
| `Implemented` | Implemented, with the date |
| `Deferred` | Set aside, with the reason |
| `Rejected` | Deliberately not done; kept as a record |
| `Superseded by NNNN` | Replaced by a later RFC |

A status may be followed by a date and a short remark, for example
`Implemented (2026-11-05) — written retroactively`.

## Conventions

- **File name:** `NNNN-kebab-case-title.md`. The number is the next free one, taken when the file
  is created. It is an identifier, not an order, and is never changed or reused.
- **Header fields:** `Status`, `Type` (`Fix`, `Feature`, `Refactor`, `Design decision`, or
  `Fix and design decision`), `Created`, `Branch`.
- **Sections, in this order:** Summary, Motivation, Detailed Design, Rationale and Alternatives,
  Scope, Relationship to Other RFCs, Test Plan, Unresolved Questions, Revision Log. Further
  sections are added where needed, such as Backwards Compatibility or an appendix on how a
  behavior was measured.
- **Changes after the decision:** the text of an accepted or implemented RFC is not rewritten.
  What changes later is added to its Revision Log, newest entry first. A decision that is
  replaced gets a new RFC, and the old one is marked `Superseded by NNNN`.
- **Keeping this file current:** a new RFC and every change of a status are entered in the
  index below in the same commit.

## Index

| RFC | Type | Status |
|---|---|---|
| [0001 — Template Placeholder Escaping](0001-template-placeholder-escaping.md) | Feature | Implemented (2026-09-05) |
| [0002 — Ordered-Components-Key Collision](0002-ordered-components-key-collision.md) | Fix | Implemented (2026-09-03) |
| [0003 — Ordered/Hybrid Mode Template Injection](0003-ordered-mode-template-injection.md) | Fix | Implemented (2026-09-04) |
| [0004 — Template Placeholder Case-Sensitivity Mismatch](0004-template-placeholder-case-sensitivity-mismatch.md) | Fix | Implemented (2026-09-04) |
| [0005 — Centralized Template Tokenizer](0005-centralized-template-tokenizer.md) | Refactor | Deferred — no user-facing benefit; would reopen the template validation and rendering path |
| [0006 — Release-Management-Token Key Collision](0006-release-management-token-key-collision.md) | Fix | Implemented (2026-09-03) |
| [0007 — Release Management Sequential Value Collision](0007-release-management-sequential-value-collision.md) | Fix | Implemented (2026-09-05) |
| [0008 — Release Management Token Case-Insensitivity](0008-release-management-token-case-insensitivity.md) | Fix | Implemented (2026-09-06) |
| [0009 — Release Management Cross-Item Sequential Value Collision](0009-release-management-cross-item-value-collision.md) | Fix | Implemented (2026-09-07) |
| [0010 — Release Management Custom Regex Pattern Value Collision](0010-release-management-custom-regex-pattern-value-collision.md) | Fix | Deferred — no known exploitable path |
| [0011 — Release Management Bump Mode Resolver](0011-release-management-bump-mode-resolver.md) | Refactor | Implemented (2026-09-08) |
| [0012 — Release Management Placeholder Mode Literal Parenthesis Escape](0012-release-management-placeholder-mode-literal-paren-escape.md) | Fix | Implemented (2026-09-08) |
| [0013 — Release Management Mixed Pattern Syntax Validation](0013-release-management-mixed-pattern-syntax-validation.md) | Fix | Implemented (2026-09-08) |
| [0014 — Release Management Explicit Pattern Mode Field](0014-release-management-explicit-pattern-mode-field.md) | Feature | Deferred — design direction agreed, implementation not scheduled |
| [0015 — Release Management Custom Exceptions](0015-release-management-custom-exceptions.md) | Feature | Deferred — design direction agreed, implementation not scheduled |
| [0016 — Release Management Placeholder Mode Literal Brace Escape](0016-release-management-placeholder-mode-literal-brace-escape.md) | Fix | Implemented (2026-09-08) |
| [0017 — Cross-Dependency Detection False Positive for Independent Components](0017-cross-dependency-detection-false-positive.md) | Fix | Implemented (2026-09-09) |
| [0018 — Cross-Collector Same-Type Name Collision Silently Drops a Component](0018-cross-collector-same-type-name-collision.md) | Fix | Implemented (2026-09-10) |
| [0019 — Release Management Silent Zero-Match Bump File](0019-release-management-silent-zero-match-bump-file.md) | Fix | Implemented (2026-09-29) |
| [0020 — Source File Encoding Corruption](0020-source-file-encoding-corruption.md) | Fix | Implemented (2026-09-30) |
| [0021 — Free Mode Using Collector Duplication](0021-free-mode-using-collector-duplication.md) | Fix | Implemented (2026-10-14) |
| [0022 — Bump Files Backup WhatIf False Collision](0022-bump-files-whatif-false-collision.md) | Fix | Implemented (2026-10-29) |
| [0023 — Source Location Silent Mis-Resolution](0023-source-location-silent-mis-resolution.md) | Fix | Implemented (2026-11-04) |
| [0024 — Source Map Format Version and Schema](0024-source-map-format-version.md) | Design decision | Implemented (2026-11-04) |
| [0025 — Warnings from Classes and -WarningVariable](0025-class-warnings-warningvariable.md) | Design decision | Implemented (2026-11-04) |
| [0026 — Transactional File Writes in Release Management](0026-release-management-transactional-file-writes.md) | Fix and design decision | Implemented (2026-11-05) |
| [0027 — Letter Case in Release Management Comparisons](0027-release-management-letter-case-comparisons.md) | Fix and design decision | Implemented (2026-11-25) |
| [0028 — Path Resolution Against the PowerShell Location](0028-path-resolution-powershell-location.md) | Fix and design decision | Implemented (2026-11-05) |
| [0029 — The Project Context Per Command Call](0029-project-context-per-command-call.md) | Fix and design decision | Implemented (2026-12-04) |
| [0030 — Paths Read Literally](0030-paths-read-literally.md) | Fix and design decision | Draft |
| [0031 — Project Root Interface](0031-project-root-interface.md) | Design decision | Draft |
| [0032 — One Base for Every Path](0032-one-base-for-every-path.md) | Design decision | Draft |
| [0033 — Empty Configuration Paths](0033-empty-configuration-paths.md) | Fix | Draft |
| [0034 — The Build Reads the Configuration](0034-build-reads-the-configuration.md) | Fix and design decision | Draft |
| [0035 — Cmdlet and Class Names](0035-cmdlet-and-class-names.md) | Design decision | Draft |
| [0036 — Project Names](0036-project-names.md) | Fix and design decision | Implemented (2026-12-05) |

## Related documents

- [`IMPLEMENTATION-PLAN.md`](IMPLEMENTATION-PLAN.md) is not an RFC. It records the build order
  of RFC 0001 to 0004 and 0006 to 0009; all its phases are done.
- [`../adr/`](../adr/) holds six architecture decision records from February to August 2026.
  They predate the RFCs. Five are accepted and remain in force; ADR 0005 is a proposal that has
  not been decided. New decisions are recorded as RFCs. An RFC that touches an ADR names it; an
  RFC that replaces one marks the ADR as superseded, with a link in both directions.
