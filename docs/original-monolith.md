# The original monolith

A perlc-style tool was first written for a codebase like this one. perlc is not
that tool: it was written from scratch, years later, sharing the idea and none
of the code. Below, "the original tool" is the earlier one, and "perlc" is this
repository.

**Past experience.** This is one monolith, not a model of all of them, and it may
no longer exist. perlc should still work for it. A change that would break it
needs a good reason.

## Equivalent configuration

How perlc would be configured for this codebase today. The original tool had no
such file, and the names are made up.

```yaml
default_cli:
  ignore:
    - QA/RunsAtBegin.pm
    - OldVersions/
    - Reference/
  isolated_namespace:
    - 'OtherProduct::'
    - 'QA::'
  plugin:
    - App::perlc::Plugin::UseStrict
    - PerlcPlugin::AllowOnlyQA
custom_options:
  -
    name: no-soap
    description: 'Skip the SOAP modules'
    default_cli:
      ignore:
        - 'Soap::'
  -
    name: testdb
    description: 'Use the test database'
    default_cli:
      setup_eval_cmd:
        - '../bin/testdb_env --as-perl'
```

`perlc` applies the defaults for everyone. `perlc --no-soap` and
`perlc --testdb` are there when wanted. The rest of this page says why each was
needed.

## Code that needed rules

| Code | In perlc |
| --- | --- |
| A QA module that did work in a `BEGIN` block | `--ignore` |
| Two directories of old modules, kept for reference during a rewrite | `--ignore` |
| QA code, which the rest of the code should never use | `--isolated-namespace` |
| A second product, merged in | `--isolated-namespace` |

**The QA code** was meant for the QA systems, not staging or production. Loading
it last helped by itself: a failure there meant that everything else had already
passed, so work could go on.

**The second product** began as scripts of its own, turned into packages and
merged in. Nothing else used it, and isolating it from the start kept the two
products apart.

### A guard that had to let the check through

Some QA tools were meant only for tests. Each used a small guard module, which
died unless the running program was under `t/`. The generated script ran from the
temporary directory, so the guard stopped the compile check too.

An environment variable turned the guard off, set just before the QA namespace
loaded. In perlc, that would be a small plugin with
`on_runtime_namespace_start`, `PerlcPlugin::AllowOnlyQA` above. It works in any
sort order, since isolated namespaces always come last. It can't be in `QA::`
itself, as it loads first, which would break the isolation.

The guard could be dodged, and that was fine. It was there to catch an honest
mistake.

## The codebase

- One git repository, with thousands of interdependent modules in one lib
  directory, `site_perl`, at its top level.
- Many developers, and for years no CI.
- Deployed as an RPM holding most of the repository, in the same layout, to every
  box of a distributed system: QA, staging and production.
- Loading a module could do real work, such as connecting to the database its
  configuration named.

## How the original tool was used

1. **Before a QA build.** The build ran `perl -c` on each file. As the code grew,
   that came to take 30 minutes. When a file failed, someone had to be called to
   fix it, and the build started over. The original tool checked everything with
   one `perl -c`.
2. **Before a push.** It was soon fast enough, and useful enough, that every
   developer ran it. Without CI, code that didn't compile stopped everyone who
   pulled it.
3. **On a new box.** It was one of the first checks after a deploy, before the
   box's services started and it joined the rest.
4. **In CI,** once there was one, against a test database.

## On a development box

The question was **does my change compile?**

| What was needed | In perlc |
| --- | --- |
| Run it from anywhere in the checkout | The search up from the current directory |
| Several checkouts, only one of them in `PERL5LIB`. Check the one I'm in, and tell me when it isn't the one in `@INC` | The current directory comes before `@INC`, with a note when `@INC` holds another copy |
| See which checkout and branch passed | Both are in the generated script's name, so in `syntax OK` too |
| Skip slow code that rarely changed: many near copies of the same SOAP modules | A custom option, `--no-soap` |
| Require `use strict` everywhere | `App::perlc::Plugin::UseStrict`, saved as a default |

## On a deployed box

There was no git checkout, so the original tool found the code through `@INC`. It
answered two questions:

- **Is the code all there?** A new box might not be configured yet, or allowed to
  reach the database. An option pointed the configuration at a test database. It
  ran a script in the repository that printed Perl code to set environment
  variables. In perlc, that is a custom option, `--testdb`, using
  `--setup-eval-cmd`.
- **Is the box configured?** Without that option, modules connected to the box's
  own database as they loaded, so a wrong configuration failed the check.

## How it was configured

- **Finding the lib directory.** The original tool looked for a module of its own,
  kept in the lib directory: up from the current directory, then by loading it
  from `@INC`. perlc looks for its saved configuration instead.
- **The rules.** They were mostly hard-coded in the tool. A separate ignore file
  was added later, and hardly used, as the ignores rarely changed. perlc saves
  them in one place, and they apply to everyone by default.
