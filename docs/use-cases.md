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

In the lib directory's parent, beside `lib`, naming it. `--config-in-lib` saves it
in the lib directory instead. Decided in #691, and done in #704.

| Where | For | Against |
| --- | --- | --- |
| **The parent** | `make install` leaves it alone. Sits beside `.perltidyrc` and the like, where people look for configuration | Has to name its lib directory. From `@INC`, perlc has to look one level up |
| **The lib directory** | Its location says what it configures. It is deployed with the modules | `make install` installs it, which a CPAN distribution doesn't want. Out of sight |

Why the parent:

- An installed `.perlcrc` has been a real nuisance (#60), and the parent ends it
  without the author doing anything.
- The original monolith deployed most of its repository in the same layout, so
  one level up from `@INC` can still find the file.
- The option covers the theoretical cases that the parent doesn't.

The lib directory was the first choice for two reasons: it made a name such as
`site_perl` easy to support, and the search of `@INC` simple. The idea came from
the original tool, which marked its lib directory with a module inside.

What the move settled:

- **Naming the lib directory.** The file's `lib_dir` is the name of a directory
  beside it, or `.` for the one it is in. Every save writes it. A file without
  one means `.`, so those saved before the move keep working. Nobody is asked to
  edit the file by hand: `perlc config add` moves it, and updates a renamed lib
  directory.
- **Only one per lib directory.** With two, perlc stops, names both and says to
  delete one. There is no precedence rule, as having both is a mistake.
- **The search from the cwd.** In each directory, its own file, then one in a
  child that is for that child. One for a grandchild is another project's, as in
  a directory of checkouts.
- **Where the search stops,** such as at a git root, a file above would never be
  found, so the file is saved in the lib directory.
- **`--lib` names another directory.** The file applies only to the one it names.
- **The lib directory was renamed.** perlc stops and says the saved one is gone.
- **Another user's file.** A `.perlcrc` can run commands, so the parent's must
  have the same owner as the lib directory, even with `--lib` (#634).
- **Problems found in `@INC`** warn and are ignored, as a stray file there
  shouldn't stop the check of something else.
- **Relative paths** in saved options are relative to the lib directory, wherever
  the file is.
