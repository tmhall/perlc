# perlc

Compile check a whole Perl repository with a single perl -c.

The name is `perl -c`: perlc does what `perl -c` does, for every module in the
repository at once.

## A tool for development

Lazily loading modules saves memory and startup time, but it also means a
service can start with syntax or strictures errors that are only discovered at
runtime.

perlc is for a developer in the middle of a change. Run it from anywhere inside
any repository, without knowing which modules it holds or how its code starts
up. perlc finds the lib directory, builds one startup file that uses every
module in it, and runs `perl -c` on that file. The output is exactly what
`perl -c` prints, and it comes back in seconds, fast enough to check after
every edit.

When the check fails, perlc helps find where the error came from:

- `--verbose` prints each package as it loads, so an exception can be traced to
  the package that raised it
- `--warn-with-stack-trace` adds a stack trace to each warning, even one from
  within a CPAN module
- `--script-only` writes the startup file without running it, so it can be run
  by hand, such as with `perl -d`

## What perlc adds

- `--isolated-namespace` loads a namespace last, and fails if other code already
  loaded it, such as QA code that primary services should never use.
- `--fake-missing-cpan` gets past a newly added CPAN dependency that isn't
  installed yet. CPAN has the opposite, `Test::Without::Module` and
  `Devel::Hide`, which hide modules that are installed.
- Options can be saved to the lib directory's `.perlcrc`, as defaults or behind
  a custom option of your own.
- `--env-override-json`, `--setup-do` and `--setup-eval-cmd` change the
  configuration before any module loads, such as `%ENV` or `@INC`. Code that
  reads its configuration as it loads can then be checked anywhere, and against
  a test database rather than a live one, even on a production host.
- Plugins can filter and order the modules loaded, and run code around each
  one. Many of perlc's own options are plugins.

## How it differs from other modules

`Test::LoadAllModules` and `Test::UseAllModules` also load every module in one
process, but from a test script, with a `use_ok` for each module, and they need
to be told which modules: a namespace, or the `MANIFEST`. `Module::Find`'s
`useall` loads a namespace from Perl code. perlc is a command that needs no
setup, and prints `perl -c`'s own output rather than TAP.

`Test::Compile` checks each file in its own process, which catches more but is
slower; see the next section.

## What one process can miss

Because perlc loads every module in one process, a module missing a `use` line
still passes when another module has already loaded what it needs.
`Test::Compile` checks each file in its own process and can catch that, but in
an interdependent code base it rarely does, since each file's own dependencies
usually load the missing module anyway. In exchange, perlc is fast: checking
each of 4000 interdependent packages on its own took 30 minutes, as each check
loaded much of the code base all over again, while perlc checks them all in
seconds.

## Install

```bash
cpanm https://github.com/tmhall/perlc.git
```

Or from a checkout:

```bash
perl Makefile.PL && make && make test && make install
```

## Usage

From anywhere inside a repository:

```bash
perlc
```

perlc finds the lib directory to check: the nearest directory with a saved
`.perlcrc`, or else the directory holding most of the modules in the git
repository. Use `--lib <dir>` to name it.

Some common options:

```bash
# Skip a directory, a package, or everything beneath a namespace
perlc --ignore QA/ --ignore Legacy::Report --ignore Legacy::

# Load a namespace last, and fail if other code already loaded it
perlc --isolated-namespace QA::

# Get past a newly added CPAN dependency you have not installed yet
perlc --fake-missing-cpan New::Cpan::Module

# Show each package as it loads, and add a stack trace to warnings
perlc --verbose --warn-with-stack-trace
```

Options can be saved to the lib directory's `.perlcrc`, either as defaults or
behind a custom option of your own. A custom option can skip code you aren't
changing, to keep each check quick, or point the configuration at a local test
database in any environment:

```bash
perlc config add --ignore QA/
perlc config add no-soap --description 'Skip the Soap modules' --ignore Soap::
perlc config add testdb --description 'Point to the test db' \
    --setup-eval-cmd '../bin/testdb_env --as-perl'
perlc --no-soap --testdb
perlc config list
```

See `perlc --man` for every option, including environment overrides and
plugins, and `perldoc App::perlc::Plugin` to write a plugin of your own.

## License

Copyright Miller Hall.

This program is free software; you can redistribute it and/or modify it under
the same terms as Perl itself. See [LICENSE](LICENSE) and
<https://dev.perl.org/licenses/>.
