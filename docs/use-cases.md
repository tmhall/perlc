# Use cases

Read this before proposing a design. Whether one is right depends on which of
these it serves. Keep it up to date as they change.

Each says how we know it: **in use now**, **past experience**, or **a guess**. A
guess shouldn't outweigh a use case someone has lived.

## A CPAN distribution

**In use now.**

- **Situation:** one `lib` at the git root, with anything from a single module to
  a few dozen.
- **Used for:** seeing what is in a repository. `perlc -v` lists every module in
  it, in order, and shows that each one compiles.
- **Needs:** to work with no options and nothing saved, and to add nothing to
  what the distribution installs.
- **Served by:** finding the lib directory from git, and `--verbose`. The other
  options are mostly for a monolith.

## The original monolith

**Past experience.** [Its own page](original-monolith.md) starts with an
equivalent configuration, the quickest way to see what it needed.

- **Situation:** thousands of modules in one lib directory, many developers, and
  a deploy to boxes without git.
- **Used for:** checking a change before a push, and checking a new box before
  its services start.
- **Needs:** one fast check of everything, rules saved for everyone, and finding
  the code from the current directory or from `@INC`.
- **Served by:** most of perlc: `--ignore`, `--isolated-namespace`,
  `--setup-eval-cmd`, plugins, custom options and saved configuration.

## Other monoliths

**A guess.** They won't match the original one. They may have had CI from the
start, deploy with containers, or keep their code in several lib directories.
When we meet a real one, it gets an entry of its own.

## Several services in one repository

**A guess.** Lib directories that are cousins, such as `services/a/lib` and
`services/b/lib`, each with a `.perlcrc` of its own. Siblings, two lib
directories side by side, aren't realistic.

## Open question: where the `.perlcrc` is saved

It stays in the lib directory for now.

The idea came from the original tool, which marked its lib directory with a
module inside. That directory was named `site_perl`, and had to be found without
anyone naming it. That is where the idea came from, not a reason to keep it.

| Where | For | Against |
| --- | --- | --- |
| **The lib directory** | Its location says what it configures. It is found from `@INC` on a deployed box, as the original monolith needs | `make install` installs it, which a CPAN distribution doesn't want (#691) |
| **The parent** | Never installed. Sits where other tools keep their configuration | Has to name its lib directory, relative to itself: `lib`, `site_perl`, or `.` when the git root is the lib directory. From `@INC`, perlc would have to look one level up |
| **Either, by an option** | Each use case gets what suits it | perlc looks in both places |

In the parent, a `.perlcrc` that names no lib directory could mean the directory
it is in, so existing ones would keep working.

A CPAN distribution rarely needs a saved `.perlcrc` at all, so the cost of
installing one may be small.
