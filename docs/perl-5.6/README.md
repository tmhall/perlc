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
- Nice to have. Not worth the work.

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
