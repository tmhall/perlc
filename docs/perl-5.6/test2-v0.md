# Test2::V0 on Perl 5.6

Won't install: it needs Term::Table, which needs 5.8.1. Test::More does work,
from Test-Simple 1.302199. Later ones need Term::Table too.

## Plan

`Local::Test2`, in `t/lib`. Tests use it instead of `Test2::V0`.

- 5.8.1 and up: passes `Test2::V0` through.
- Below: same names, on Test::More. About 50 lines.
- `is` becomes `is_deeply` when either side is a reference. Looser: ignores
  the class of an object. Fine, newer Perls still check it.
- `T()`, `F()` and `object { }` have no match. Only `relative_file.t` uses
  them: rewrite it, or skip it.

Keep the prototypes. Without them, a function returning an empty list shifts
the arguments.

## Tried

Whole suite on 5.6.2, 2026-12-23, with this and our own
[capture](capture-tiny.md): 36 of 45 test files pass. The other 9:

| Test | Why |
| --- | --- |
| `relative_file.t` | `T()`, `F()`, `object { }`. |
| `install.t` | `Makefile.PL` still says 5.8.3. |
| `00-report.t`, `test_perlc.t` | The test's own `open` needs 5.8. |
| `on_runtime_require.t` | The test's own require override gets `strict`, not `strict.pm`. |
| `util_all_any.t` | 5.6 can't parse `{ length > 1 }`. |
| `util_perl_literal.t` | A wide character comes out as bytes. |
| `help.t` | 5.6.2's Text::Wrap indents with tabs. |
| `isolated_namespace_require.t` | Package loaded before perlc isn't reported. Cause not found. |

## Rejected

- Fix Term::Table. Four lines, but never wait on upstream.
- Move every test to Test::More. 44 files, and worse failure output everywhere.
