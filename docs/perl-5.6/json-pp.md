# JSON::PP on Perl 5.6

Needs 5.8. Only `--env-override-json` uses it.

## Plan

Old JSON::PP works on 5.6.2: 4.07 and older, with JSON::PP::Compat5006. A user
who wants the option installs both by hand.

- `build_add_config` tries to load JSON::PP. Doesn't load: error. It names the
  versions that work, and `--setup-do`.
- `Makefile.PL` requires JSON::PP only on 5.8 and up.
- Tests for the option skip if JSON::PP doesn't load.

`--env-override-json` tried on 5.6.2, with JSON::PP 4.04. Works.

`--setup-do` does the same with a Perl file, no JSON::PP. Works on 5.6.2:

    # t/setup_env.pl
    $ENV{DB} = 'test';
    delete $ENV{DEBUG};
    1;

    perlc --setup-do ../t/setup_env.pl

## Alternative

Just blow up. Below 5.8, the option is always an error: use `--setup-do`.

## Rejected

- Write our own JSON parser. More code, and the option has a substitute.
