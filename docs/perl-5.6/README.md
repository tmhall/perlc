# Perl 5.6

Set aside, December 2026. Minimum stays 5.8.3. 5.6 is the lowest we'd ever go.

## Why we wanted it

- `perl -c` is basic, core Perl. A wrapper for it should go as low as it can.
- perlc checks code with its own perl. Lower minimum, more code it can check.
- Test2 declares 5.6.2. (Half true: its core runs there, `Test2::V0`
  won't install.)

## Why we stopped

- Test2 was the main reason, and it doesn't hold up. Our tests use `Test2::V0`,
  which needs Term::Table, which needs 5.8.1.
- No known users on 5.6.
- Nice to have. [Not worth the work](#is-it-worth-it).

Reopen if a real user needs it.

## How we'd do it

Work around dependencies. Never wait on upstream: old pull requests sit for
years. Same pattern each time: the real module where it runs, our own small
version below that. Pick by Perl version, not by what's installed.

On each page: **Plan** is what we'd do first. **Alternative** also works, at a
different cost. **Rejected** doesn't work, or we don't want it.

Two goals. perlc can run on 5.6 without its tests running there.

Tried on 5.6.2, 2026-12-23. [How to install it](installing-perl-5.6.2.md).

### perlc

Patched copy ran, and checked its own `lib`.

| Blocker | Plan |
| --- | --- |
| [YAML::Tiny](yaml-tiny.md) needs 5.8.1 | Data::Dumper instead, for `.perlcrc`. |
| [JSON::PP](json-pp.md) needs 5.8 | Only `--env-override-json` uses it. Old version works, else error. |
| [perlc's own code](perlc-code.md) uses 5.8 features | Small edits, 4 files. |
| Core modules too old or missing | Easy: install Carp, PathTools, Getopt::Long and parent from CPAN. |

### Tests

37 of 45 test files pass, with trial stand-ins. To skip them all, `Makefile.PL`
drops their prerequisites.

| Blocker | Plan |
| --- | --- |
| [Test2::V0](test2-v0.md) needs 5.8.1, through Term::Table | Stand-in for Term::Table, 17 lines. |
| [Capture::Tiny](capture-tiny.md) declares 5.6, but dies there | Stand-in. Own capture, about 25 lines. |
| Core modules too old | Easy: install File::Path and File::Temp from CPAN. |
| cpanm doesn't run on 5.6.2 | CI installs modules by hand. |

## Is it worth it?

No, until a real user needs it. Cost is moderate and permanent. Benefit is
close to zero.

| Cost | Once | For good |
| --- | --- | --- |
| perlc | 4 files, two `.perlcrc` formats, prerequisites that depend on the Perl. | Old-Perl branches. Every change must work on a Perl from 2003. |
| Tests | Two stand-ins, 8 failing files. | A later Test2 can break its stand-in. |
| CI | A 5.6.2 job, without cpanm. | Old pinned module versions. |

Benefit:

- Users: none known. They'd have to install about ten modules by hand.
- Good design: already shown. A patched copy ran, with small edits.
- Big old repositories: 5.8.3 covers most.

Don't ship perlc without the tests. That claims support nothing checks.

If a user turns up: give them a patched copy to try first. If it helps, do the
tests and CI.
