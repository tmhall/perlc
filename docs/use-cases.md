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
`services/b/lib`, each with a `.perlcrc` of its own.

## Theoretical cases

**Guesses.** Nobody has met one. They are here so that a design says what happens
to each, not so that it is built around them. We owe each one of three things: it
works by default, it works with an option, or perlc stops with a clear error.

| Case | How likely | What we owe it |
| --- | --- | --- |
| Only the lib directory is deployed, without the rest of the repository, as in a container | Plausible | Works with an option |
| The git root is the lib directory | Unlikely | Works by default |
| Two lib directories side by side, with the same parent | Close to zero | Works with an option |

## Where the `.perlcrc` is saved

It is in the lib directory today. **The plan is to save it in the parent by
default,** beside `lib`, with an option to save it in the lib directory (#691).

| Where | For | Against |
| --- | --- | --- |
| **The lib directory** | Its location says what it configures. It is found from `@INC` on a deployed box, as the original monolith needs | `make install` installs it, which a CPAN distribution doesn't want. Out of sight |
| **The parent** | `make install` leaves it alone. Sits beside `.perltidyrc` and the like, where people look for configuration | Has to name its lib directory. From `@INC`, perlc has to look one level up |

Why the parent:

- An installed `.perlcrc` has been a real nuisance (#60), and the parent ends it
  without the author doing anything.
- The original monolith deployed most of its repository in the same layout, so
  one level up from `@INC` can still find the file.
- The option covers the theoretical cases that the parent doesn't.

The lib directory was the first choice for two reasons: it made a name such as
`site_perl` easy to support, and the search of `@INC` simple. The idea came from
the original tool, which marked its lib directory with a module inside.

What the move has to settle:

- **Naming the lib directory.** The file names it relative to itself, such as
  `lib` or `site_perl`. One that names none means the directory it is in, so
  existing files keep working, and so does one at a git root that is the lib
  directory.
- **Both files exist.** perlc stops and names both.
- **`--lib` names another directory.** The file applies only to the one it names.
- **The lib directory was renamed.** perlc stops and says the saved one is gone.
- **Another user's file.** A `.perlcrc` can run commands, so the ownership check
  (#634) has to cover the parent too.
