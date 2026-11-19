#!/usr/bin/env perl

use strict;
use warnings;

## no critic (RequireExtendedFormatting) the patterns match literal messages

use Test2::V0;

plan 15;

use FindBin qw($Bin);
use lib "$Bin/../lib", "$Bin/../../lib";

use Path::Tiny qw(path);

use Local::PerlcTest qw(
    make_repo
    run_perlc
    temp_dir
);

# Each test builds its own small repo, so deliberately broken modules are never
# committed, where perltidy and perlcritic checks would reject them.

my %clean = (
    'Foo.pm'       => "package Foo;\nuse strict;\nuse warnings;\nuse Foo::Bar;\n1;\n",
    'Foo/Bar.pm'   => "package Foo::Bar;\nuse strict;\nuse warnings;\n1;\n",
    'Foo/Baz2.pm'  => "package Foo::Baz2;\nuse strict;\nuse warnings;\n1;\n",
    'Foo/Baz10.pm' => "package Foo::Baz10;\nuse strict;\nuse warnings;\n1;\n",
);

my $broken = "package Broken;\nuse strict;\nuse warnings;\nsub oops { \$undeclared = 1 }\n1;\n";

subtest 'clean repository passes' => sub {
    plan 2;

    my $repo   = make_repo( \%clean );
    my $result = run_perlc( '--repository', $repo );

    is( $result->{exit}, 0, 'exit 0' ) or diag $result->{stderr};
    like( $result->{stderr}, qr/syntax OK/, 'perl -c reports syntax OK' );
};

subtest 'strict error fails' => sub {
    plan 3;

    my $repo   = make_repo( { %clean, 'Broken.pm' => $broken } );
    my $result = run_perlc( '--repository', $repo );

    isnt( $result->{exit}, 0, 'non-zero exit' );
    like( $result->{stderr}, qr/Global symbol "\$undeclared" requires explicit package name/, 'reports the error' );
    like( $result->{stderr}, qr/Broken\.pm/,                                                  'names the file' );
};

subtest '--ignore skips the broken package' => sub {
    plan 1;

    my $repo   = make_repo( { %clean, 'Broken.pm' => $broken } );
    my $result = run_perlc( '--repository', $repo, '--ignore', 'Broken' );

    is( $result->{exit}, 0, 'exit 0' ) or diag $result->{stderr};
};

subtest '--ignore must match something' => sub {
    plan 2;

    my $repo   = make_repo( \%clean );
    my $result = run_perlc( '--repository', $repo, '--ignore', 'Nope::' );

    isnt( $result->{exit}, 0, 'non-zero exit' );
    like( $result->{stderr}, qr/--ignore Nope:: does not match anything/, 'explains why' );
};

subtest '--ignore rejects paths outside the repository' => sub {
    my @values = ( '../Foo.pm', '/etc/Foo.pm' );

    # Two assertions per value
    plan 2 * @values;

    my $repo = make_repo( \%clean );

    for my $value (@values) {
        my $result = run_perlc( '--repository', $repo, '--ignore', $value );

        isnt( $result->{exit}, 0, "$value: non-zero exit" );
        like( $result->{stderr}, qr/path must be relative to the repository/, "$value: explains why" );
    }
};

subtest '--test-script builds the script without running it' => sub {
    plan 4;

    my $repo   = make_repo( \%clean );
    my $result = run_perlc( '--repository', $repo, '--test-script', '--name', "e2e_$$" );

    is( $result->{exit}, 0, 'exit 0' ) or diag $result->{stderr};

    chomp( my $script_path = $result->{stdout} );
    my $script = path($script_path);

    ok( $script->is_file, 'prints the path of the script' );
    like( $script->basename, qr/\Aperlc_e2e_$$\.pl\z/, 'named by --name' );

    my @used = $script->slurp_utf8 =~ /^.* use (\S+) \(\);/mg;

    is( \@used, [qw(Foo Foo::Bar Foo::Baz2 Foo::Baz10)], 'every package, naturally sorted' );

    $script->remove;
};

subtest 'symlinked dirs are compile checked, stopping at a loop' => sub {
    plan skip_all => 'symlinks unsupported' if !eval { symlink '', ''; 1 };

    plan 2;

    my $outside = temp_dir('outside');
    $outside->child('Bar.pm')->spew_utf8("package Linked::Bar;\nuse strict;\nuse warnings;\n1;\n");

    my $repo = make_repo( \%clean );
    symlink $outside, $repo->child('Linked')      or die "Unable to link Linked: $!";
    symlink '..',     $repo->child( 'Foo', 'Up' ) or die "Unable to link Foo/Up: $!";

    my $result = run_perlc( '--repository', $repo, '--test-script' );

    is( $result->{exit}, 0, 'exit 0' ) or diag $result->{stderr};

    chomp( my $script_path = $result->{stdout} );
    my $script = path($script_path);

    my @used = $script->slurp_utf8 =~ /^.* use (\S+) \(\);/mg;

    is( \@used, [qw(Foo Foo::Bar Foo::Baz2 Foo::Baz10 Linked::Bar)], 'the linked package, once each' );

    $script->remove;
};

subtest '--isolated-namespace' => sub {
    plan 3;

    my %files = (
        'App.pm'       => "package App;\nuse strict;\nuse warnings;\n1;\n",
        'QA/Helper.pm' => "package QA::Helper;\nuse strict;\nuse warnings;\n1;\n",
    );

    my $repo   = make_repo( \%files );
    my $result = run_perlc( '--repository', $repo, '--isolated-namespace', 'QA::' );

    is( $result->{exit}, 0, 'passes when nothing else uses it' ) or diag $result->{stderr};

    $repo   = make_repo( { %files, 'App.pm' => "package App;\nuse strict;\nuse warnings;\nuse QA::Helper;\n1;\n" } );
    $result = run_perlc( '--repository', $repo, '--isolated-namespace', 'QA::' );

    isnt( $result->{exit}, 0, 'fails when used by other code' );
    like( $result->{stderr}, qr/--isolated-namespace QA:: was already loaded by other code: QA\/Helper\.pm/, 'explains why' );
};

subtest '--fake-missing-cpan' => sub {
    plan 8;

    my $repo
        = make_repo( { 'NeedsCpan.pm' => "package NeedsCpan;\nuse strict;\nuse warnings;\nuse Not::Installed::Yet;\n1;\n" } );

    my $result = run_perlc( '--repository', $repo );
    isnt( $result->{exit}, 0, 'fails without it' );
    like( $result->{stderr}, qr{Can't locate Not/Installed/Yet\.pm}, 'missing module' );

    $result = run_perlc( '--repository', $repo, '--fake-missing-cpan', 'Not::Installed::Yet' );
    is( $result->{exit}, 0, 'passes with it' ) or diag $result->{stderr};
    like( $result->{stderr}, qr/Ignoring use of Not::Installed::Yet/, 'warns of the fake' );

    $result = run_perlc( '--repository', $repo, '--fake-missing-cpan', 'Not::Installed::Yet', '--quiet-fake-missing-cpan' );
    is( $result->{exit}, 0, 'passes quietly' ) or diag $result->{stderr};
    unlike( $result->{stderr}, qr/Ignoring use/, 'without the warning' );

    $result = run_perlc( '--repository', $repo, '--fake-missing-cpan', 'NeedsCpan::Thing' );
    isnt( $result->{exit}, 0, 'may not fake a package of the repository' );
    like( $result->{stderr}, qr/is within the namespace of the repository/, 'explains why' );
};

subtest '--env-override-json applies before any package is used' => sub {
    plan 4;

    my $repo = make_repo(
        {   'NeedsEnv.pm' => <<'END_OF_PM',
package NeedsEnv;
use strict;
use warnings;
BEGIN { die "PERLC_TEST_ENV is not set\n" if ( $ENV{PERLC_TEST_ENV} // '' ) ne 'on' }
1;
END_OF_PM
        }
    );

    local $ENV{PERLC_TEST_ENV} = undef;

    my $result = run_perlc( '--repository', $repo );
    isnt( $result->{exit}, 0, 'fails without it' );

    $result = run_perlc( '--repository', $repo, '--env-override-json', '{"PERLC_TEST_ENV":"on"}' );
    is( $result->{exit}, 0, 'passes with it' ) or diag $result->{stderr};

    $result = run_perlc( '--repository', $repo, '--env-override-json', '["not","a","hash"]' );
    isnt( $result->{exit}, 0, 'rejects json that is not a hash' );
    like( $result->{stderr}, qr/must be a json hash/, 'explains why' );
};

subtest 'unknown options are an error' => sub {
    plan 2;

    my $repo   = make_repo( \%clean );
    my $result = run_perlc( '--repository', $repo, '--no-such-option' );

    isnt( $result->{exit}, 0, 'non-zero exit' );
    like( $result->{stderr}, qr/Unknown option: no-such-option/, 'names it' );
};

subtest '--repository must exist' => sub {
    plan 2;

    my $result = run_perlc( '--repository', '/no/such/perlc/repo' );

    isnt( $result->{exit}, 0, 'non-zero exit' );
    like(
        $result->{stderr},
        qr{\AThe --repository /no/such/perlc/repo does not exist\.\n\nUsage:},
        'explains why, before the usage'
    );
};

subtest '--plugin must load' => sub {
    plan 2;

    my $repo   = make_repo( \%clean );
    my $result = run_perlc( '--repository', $repo, '--plugin', 'No::Such::Plugin' );

    my $heading = "Could not load --plugin No::Such::Plugin:\n";

    isnt( $result->{exit}, 0, 'non-zero exit' );
    like(
        $result->{stderr},
        qr{\A\Q$heading\E    Can't locate No/Such/Plugin\.pm .*\n\nUsage:}s,
        "with Perl's error, indented, before the usage"
    );
};

subtest '--repository needs no .perlcrc' => sub {
    plan 1;

    my $repo = make_repo( \%clean );
    $repo->child('.perlcrc')->remove;

    my $result = run_perlc( '--repository', $repo );

    is( $result->{exit}, 0, 'exit 0' ) or diag $result->{stderr};
};

# CPAN distribution leaves out lib/.perlcrc, else installed beside the modules,
# so this also checks it isn't needed
subtest 'compile checks its own lib' => sub {
    plan 1;

    my $result = run_perlc( '--repository', path($Bin)->parent(2)->child('lib') );

    is( $result->{exit}, 0, 'exit 0' ) or diag $result->{stderr};
};
