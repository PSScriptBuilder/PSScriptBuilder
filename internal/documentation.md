# Documentation

How the documentation of PSScriptBuilder is organized, kept current and published. The binding
short rules are in `AGENTS.md` under "Documentation"; this file describes the procedures.

## Where things are

| Place | Holds |
|---|---|
| `docs/` | The website: Getting Started, Tutorials, Guides, Reference, Examples, Troubleshooting, Known Limitations |
| `docs/cmdlets/` | One page per cmdlet |
| `docs/reference/types.md` | The types that cmdlets return |
| `src/Public/*.ps1` | The comment-based help of each cmdlet |
| `examples/*/README.md` | The description of each example |
| `mkdocs.yml` | The navigation and the settings of the website |
| `CHANGELOG.md` | What changed between releases; its rules are in `AGENTS.md` |

## A change and its documentation

The documentation describes the release it is published with. Documentation that a change makes
untrue is corrected in that change, and an error found before a release is corrected in that
release, even if it is older.

Before a change is finished, every place that describes the changed behavior is searched: the
help of the cmdlet, its page, the guides and tutorials, the type reference, the READMEs of the
examples, the troubleshooting page and the known limitations.

## Cmdlet pages

- The pages under `docs/cmdlets/` are maintained by hand. When the help of a cmdlet changes, its
  page is changed in the same step.
- A new page follows the sections of the existing ones and is entered in the navigation in
  `mkdocs.yml` and in `docs/cmdlets/index.md`. For a cmdlet without a page, the module's build
  generates one with PlatyPS, which is then rewritten by hand (`CONTRIBUTING.md`).
- When a page is renamed or removed, the navigation is updated, and the old address leads to the
  new page.

## Wording

- A sentence holds on every supported operating system. Where systems differ, the text names the
  cause, such as the line ending or the letter case of a file system, instead of listing systems.
- How a command behaves is described in running text. The rules for admonitions are in
  `AGENTS.md`.
- A feature that is documented before its release carries the marker `*(available from x.y.z)*`.
  The markers of a version are removed when it is released (`RELEASING.md`).

## The migration page of a major release

Every major release gets a migration page; minor and patch releases get none.

- It names each breaking change with what applied, what applies now and what the user has to
  change.
- It is ordered by how many users a change affects, the most common first.
- It shows a build script and a release script before and after.
- The changelog stays complete and links to the page.

## Building and publishing the website

The website is built with MkDocs and the Material theme; the version is pinned in
`docs/requirements.txt`. It shows one state, that of the `main` branch.

**Locally.** With the requirements installed (`pip install -r docs/requirements.txt`),
`mkdocs serve` runs a preview that follows the files as they change, and `mkdocs build` writes
the website to `site/`, which Git ignores.

**Publishing** is automatic. A push to `main` that changes a file under `docs/` or `mkdocs.yml`
starts the job `trigger-github-docs` in `.gitlab-ci.yml`, which starts the workflow
`.github/workflows/deploy-docs.yml`. The workflow installs the requirements, runs
`mkdocs build` and publishes the result.
