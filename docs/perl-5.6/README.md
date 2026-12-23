# Perl 5.6

Set aside, December 2026. Minimum stays 5.8.3. 5.6 is the lowest we'd ever go.

## Why we wanted it

- `perl -c` is basic, core Perl. A wrapper for it should go as low as it can.
- perlc checks code with its own perl. Lower minimum, more code it can check.
- Test2 declares 5.6.2. (Half true: its core runs there, `Test2::V0` doesn't.)

## Why we stopped

- Test2 was the main reason, and it doesn't hold up. Our tests use `Test2::V0`,
  which needs Term::Table, which needs 5.8.1.
- No known users on 5.6.
- Nice to have. [Not worth the work](#is-it-worth-it).

Reopen if a real user needs it.

## How we'd do it

Work around dependencies. Never wait on upstream: old pull requests sit for
years. Same pattern each time: a small wrapper uses the real module where it
runs, our own subset below that. Pick by Perl version, not by what's installed.

Two goals. perlc can run on 5.6 without its tests running there.

Tried on 5.6.2, 2026-12-23. [How to install it](installing-perl-5.6.2.md).

### perlc

Patched copy ran, and checked its own `lib`.

| Blocker | Plan |
| --- | --- |
| [YAML::Tiny](yaml-tiny.md) | Data::Dumper instead, for `.perlcrc`. |
| [perlc's own code](perlc-code.md) | Small edits, 4 files. |
| [JSON::PP](json-pp.md) | Only `--env-override-json` needs it. Old version works, else error. |
| Carp, PathTools, Getopt::Long, parent | Install from CPAN. |

### Tests

36 of 45 test files pass, with trial wrappers. To skip them all, `Makefile.PL`
drops their prerequisites.

| Blocker | Plan |
| --- | --- |
| [Test2::V0](test2-v0.md) | Wrapper over Test::More. Skip what doesn't fit. |
| [Capture::Tiny](capture-tiny.md) | Wrapper. Own capture, about 25 lines. |
| File::Path, File::Temp | Install from CPAN. |
| CI | cpanm doesn't run on 5.6.2. Install by hand. |

## Is it worth it?

No, until a real user needs it. Cost is moderate and permanent. Benefit is
close to zero.

| Cost | Once | For good |
| --- | --- | --- |
| perlc | 4 files, two `.perlcrc` formats, prerequisites that depend on the Perl. | Old-Perl branches. Every change must work on a Perl from 2003. |
| Tests | Two wrappers, 44 files moved to them, 9 failing files. | Only what the wrapper offers. |
| CI | A 5.6.2 job, without cpanm. | Old pinned module versions. |

Benefit:

- Users: none known. They'd have to install about ten modules by hand.
- Good design: already shown. A patched copy ran, with small edits.
- Big old repositories: 5.8.3 covers most.

Don't ship perlc without the tests. That claims support nothing checks.

If a user turns up: give them a patched copy to try first. If it helps, do the
tests and CI.
