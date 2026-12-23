# perlc's own code on Perl 5.6

Small edits, 4 files. Tried on 5.6.2 in a patched copy: nearly every option,
the bundled plugins and Test::perlc. All worked. 36 of 45 test files pass:
[which don't](test2-v0.md#tried).

## Edits

| File | On 5.6 | Fix |
| --- | --- | --- |
| `Git.pm`, `Util.pm` | `open` can't take a piped command as a list. | `open my $fh, '-\|'` to fork, then `exec` the list. |
| `Path.pm` | No layers: no `:raw`, no `:encoding(UTF-8)`. | Leave them out. Plain bytes. |
| `Runtime.pm` | `use Foo::Bar` gives the require override `Foo::Bar`, not `Foo/Bar.pm`. | Turn a bare package name into its file. |

All below 5.8 only. Newer Perls keep today's code.

`Path.pm`: bytes are fine. Only the `.perlcrc` is read as UTF-8, and
[Data::Dumper](yaml-tiny.md) writes ASCII.

`Runtime.pm`: test the name on a copy. Matching `$file` itself turns a version
into a string, and `use 5.006` in checked code then fails.

## Modules to install

5.6.2's own are too old. Current ones work.

| Module | Without it |
| --- | --- |
| Carp | `--isolated-namespace-require` blames perlc's line, not the user's. |
| PathTools | The UseStrict plugin can't resolve paths. |
| Getopt::Long | We need 2.36, it has 2.25. |
| parent | Not core. |

## Then

- Lower `MIN_PERL_VERSION` and `use 5.008003` in `Makefile.PL`.
