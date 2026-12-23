# YAML::Tiny on Perl 5.6

Needs 5.8.1. We only use it for the `.perlcrc`.

## Plan

- 5.8.1 and up: write YAML. Read both.
- Below: write with Data::Dumper, read with `eval`. Core, and perlc already
  uses it.
- First line after the comments tells which: `{` is Data::Dumper.
- Header says what wrote it: "Written with Data::Dumper, on Perl 5.6.2."
- `Makefile.PL` requires YAML::Tiny only on 5.8.1 and up. `dynamic_config`
  becomes 1.

Moving to a newer Perl just works. Next save turns the file into YAML. Going
back doesn't: below 5.8.1, a YAML file is an error saying so.

`eval` runs the file. No new risk: perlc already runs the repository's code.

Round trip tried on 5.6.2: quotes, `$`, `@`, newlines and non-ASCII all survive.
Not built into perlc yet.

## Alternative

Write our own YAML subset, for below 5.8.1. Only what perlc writes.

- One file format on every Perl.
- Costs more: more code, and quoting is easy to get wrong.

## Rejected

- Data::Dumper on every Perl. One less dependency, but YAML is easier to read.
- Patch YAML::Tiny. Never wait on upstream.
