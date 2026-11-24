# perlc

Compile check a whole Perl repository with a single perl -c.

The name is `perl -c`: perlc does what `perl -c` does, for every module in the
repository at once.

## Why

Lazily loading modules saves memory and startup time, but it also means a
service can start with syntax or strictures errors that are only discovered at
runtime.

A common fix is to compile check every package on its own. On a code base of
4000 interdependent packages, that took 30 minutes, because each check loaded
much of the code base all over again. perlc instead builds a single startup
file that uses every module in the repository and runs `perl -c` on it, which
brings the same check down to seconds.

Tools such as `use_ok` didn't make it easy to trace where a syntax error or
warning came from. perlc keeps that simple, with options to show each package
as it loads and to add a stack trace to warnings.

## What one process can miss

perlc loads every module in one process, so a module that uses `Some::Util`
without a `use` line of its own passes when another module has already loaded
`Some::Util`. Checking each file in its own process, as `Test::Compile` does,
can catch that.

In a large, interdependent code base it rarely does. A file checked on its own
still loads its whole dependency chain, and when packages have grown to depend
on each other, that chain almost always loads `Some::Util` anyway. Then the
per-file check misses it too, and so does any service that uses the module.
What's left is a module whose own dependencies don't load what it needs,
loaded first by something small such as a script. perlc gives that up for
speed: 30 minutes become seconds.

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
behind a custom option of your own:

```bash
perlc config add --ignore QA/
perlc config add no-soap --description 'Skip the Soap modules' --ignore Soap::
perlc --no-soap
perlc config list
```

See `perlc --man` for every option, including environment overrides and
plugins, and `perldoc App::perlc::Plugin` to write a plugin of your own.

## License

Copyright Miller Hall.

This program is free software; you can redistribute it and/or modify it under
the same terms as Perl itself. See [LICENSE](LICENSE) and
<https://dev.perl.org/licenses/>.
