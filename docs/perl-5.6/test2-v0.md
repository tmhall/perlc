# Test2::V0 on Perl 5.6

Won't install: it needs Term::Table, which needs 5.8.1. That's the only thing
in the way, and it only draws the tables for failures.

## Plan

Our own `Term::Table`, in `t/perl-5.6`. 17 lines, plain columns. First on the
path below 5.8.1, so the real `Test2::V0` loads it instead.

- No test file changes.
- Never on the path for newer Perls. They use the real one.
- Install Test-Simple by hand, without Term::Table.
- `prove -It/perl-5.6 -lr t`. `make test` needs the same path, from
  `Makefile.PL`. Not tried.

It's a hack, and a fragile one. It relies on how `Test2::V0` uses Term::Table.
A later Test2 can break it. Pin Test-Simple on 5.6: 1.302226 works.

Must be there before `Test2::V0` loads. Patching the real one afterwards can't
work: it dies while loading.

## Alternative

`Local::Test2`, a wrapper. `Test2::V0` on 5.8.1 and up, same names on Test::More
below. About 50 lines. Tried: 36 of 45.

- Sturdier. Doesn't care how `Test2::V0` works inside.
- Costs more: 44 test files change to use it.
- `is` is looser: `is_deeply` ignores the class of an object.
- No `T()`, `F()` or `object { }`. Only `relative_file.t` uses them.
- Keep the prototypes. Without them, a function returning an empty list shifts
  the arguments.

Either gets there. Stand-in is cheaper, wrapper lasts better. Choose when it's
time to pay for one.

## Tried

Whole suite on 5.6.2, 2026-12-23, with the stand-in and our own
[capture](capture-tiny.md): 37 of 45 test files pass. The other 8:

| Test | Why |
| --- | --- |
| `install.t`, since removed (#711) | `Makefile.PL` still says 5.8.3. |
| `00-report.t`, `test_perlc.t` | The test's own `open` needs 5.8. |
| `on_runtime_require.t` | The test's own require override gets `strict`, not `strict.pm`. |
| `util_all_any.t` | 5.6 can't parse `{ length > 1 }`. |
| `util_perl_literal.t` | A wide character comes out as bytes. |
| `help.t` | 5.6.2's Text::Wrap indents with tabs. |
| `isolated_namespace_require.t` | Package loaded before perlc isn't reported. Cause not found. |

## Rejected

- Fix Term::Table. Four lines, but never wait on upstream.
- Move every test to Test::More. 44 files, and worse failure output everywhere.
