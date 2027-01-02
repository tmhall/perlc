# AGENTS.md

perlc: compile check a whole Perl repository with one `perl -c`. It finds the
lib directory, writes a script that uses every module in it, and runs
`perl -wc` on that script. Released on CPAN as `App-perlc`; the
repository is `tmhall/perlc`. The command is `bin/perlc`, and its POD is the
user documentation; plugin authors read `App::perlc::Plugin`.

Before proposing a design, read `docs/use-cases.md`: who perlc is for, and which
needs are real and which are guesses.

## Tests and lint

```
prove -lr t
prove -lr xt
tools/tidy-check
tools/critic-check
```

The tests sit in `t/unit`, `t/component` and `t/e2e`, so `prove` needs `-r`.
CI runs all four, and also checks that the branch and each commit name an
issue (`issue-<n>-<name>`, `Issue #<n> ...`), and that no such issue has
shipped in an earlier release: more work on one that has goes in a new issue.
`xt/author` needs Test::CodeAudit and CPAN::Changes. CI tests Perl 5.8.3 to the latest on
Linux, and the latest on Windows, on each push; `xt` runs on the latest on
Linux only, with `AUTHOR_TESTING=1`, which makes `t/01-compile.t` strict. A test run that passes but writes to stderr fails CI. CI also runs
`make distcheck` and `make disttest`.

## Pitfalls

- **Perl 5.8.3 and up.** No defined-or operator `//`, `s///r` or other later
  syntax. Perls before 5.12 warn on `split` in scalar context, so split into
  an array. 5.8.3 fails to match `$` under `/m` before an inner newline, so
  tests match `\n` instead. The Carp that Perls before 5.16 ship ends a
  message without a period, so tests accept both. A bare `require` under the
  require override can crash perl before 5.16, so that test skips there.
- **Two processes.** The build side (perlc itself, on `App::perlc::OO`) writes
  the script; the checked process runs it with `App::perlc::Runtime` and the
  plugins that have a runtime hook, dumped in with Data::Dumper. Anything the
  checked process loads can hide a `use` missing from the repository being
  checked. `xt/author/runtime_without_dependencies.t` holds the allowlist of
  what it may load; don't widen it to make a change pass.
- **Hooks are named for their stage:** `on_build_*` run in perlc,
  `on_runtime_*` in the checked process. A plugin with a runtime hook is a
  plain blessed hash of plain data, and its build methods require their
  modules lazily.
- **`MANIFEST` is kept by hand.** A new file goes in `MANIFEST` or
  `MANIFEST.SKIP`, or the `distcheck` step fails. `xt/author/pod.t` checks
  the POD of every file the `MANIFEST` lists.
- **Test helpers.** `t/lib/Local/PerlcTest.pm` has them, under `Local::`
  (`xt/author/local_namespace.t`). Make temporary directories with its
  `temp_dir`, kept under `tmp/` when a test fails, never File::Temp's
  (`xt/author/temp_dirs.t`). Every test file and subtest plans before its
  first assertion; no `done_testing`. A `.perlcrc` in a directory of the
  machine's `@INC` breaks tests that run perlc, so they skip with
  `skip_reason_for_perlcrc_in_inc`.
- **`App::perlc::Perlcrc` never searches.** It reads and writes the `.perlcrc` it
  is told to. An `App::perlc::LibCandidate`, a directory that may be the lib
  directory, finds and checks its own. `App::perlc::LibPathFinder` collects
  candidates and chooses one. Neither creates or changes a `.perlcrc`: a bad one is
  an error, and in `@INC` a warning.
- **`lib/.perlcrc`** is perlc's configuration for this repository, and marks
  `lib` for perlc to find. `MY::libscan` in `Makefile.PL` keeps it from being
  installed. perlc rewrites it, so comments added by hand are lost.
- **`$VERSION` is in `lib/App/perlc.pm`.** Each pull request adds lines under
  the one `Not Released` entry in `Changes`, each under a category heading
  (`xt/author/changes.t`). The first pull request after a release bumps
  `$VERSION` and opens that entry.
- **`README.md`** repeats `bin/perlc`'s DESCRIPTION by hand, as bullets;
  change them together.

## Settled decisions

Don't propose changing these.

- The minimum Perl stays 5.8.3. Going to 5.6 is set aside, with how it would be
  done in `docs/perl-5.6/README.md` (#568).
- The build side's classes use `App::perlc::OO`, not Moose or Moo (#205). It
  has no roles, method modifiers, delegation, `BUILD`, or type constraints
  beyond an option's type, and every default is lazy. It loads nothing else
  from perlc, and the checked process never loads it. The option logic lives
  in its `Field` and `Class`, although only `App::perlc::CLI` uses it.
- The checked process loads only what the allowlist names (#179, #285).
- Hooks are prefixed with their stage (#253). Plugins see the build and the
  runtime only through their own interfaces (#360).
- Two sort plugins with the same `build_sort_priority` die (#262).
- `--isolated-namespace-require` is savable and not experimental (#244,
  #270).
- Each option has one name: `--lib`, `--isolated-namespace`,
  `--warn-with-stack-trace`, `--script-id`, `--script-only` (#185, #186,
  #189, #255).
- `App::perlc::Perlcrc` is a class with one instance per directory (#110).
- Author tests in `xt` run on the latest Perl only (#347).
