#!/usr/bin/env perl

use strict;
use warnings;

## no critic (RequireExtendedFormatting) the patterns match literal messages

use Test2::V0;

plan 7;

use FindBin qw($Bin);
use lib "$Bin/../lib", "$Bin/../../lib";

use PerlcTest qw(make_repo run_perlc temp_dir);

my $HEADER = App::perlc::Perlcrc->HEADER;

my %files = (
    'Foo.pm'        => "package Foo;\nuse strict;\nuse warnings;\n1;\n",
    'Legacy/Old.pm' => "package Legacy::Old;\nuse strict;\nuse warnings;\n1;\n",
    'Soap/Slow.pm'  => "package Soap::Slow;\nuse strict;\nuse warnings;\n1;\n",
);

subtest 'defaults' => sub {
    plan 12;

    my $repo = make_repo( \%files );

    my $result = run_perlc( '--repository', $repo, '--config-add', '--ignore', 'Legacy::' );
    is( $result->{exit},   0,                     "--config-add exits 0" ) or diag $result->{stderr};
    is( $result->{stdout}, "--ignore Legacy::\n", 'prints what was saved' );
    like( $repo->child('.perlcrc')->slurp_utf8, qr/ignore:\n\s+- 'Legacy::'/, 'saved as yaml, one value per line' );

    $result = run_perlc( '--repository', $repo, '--config-add', '--ignore', 'Legacy::', '--ignore', 'Soap::' );
    is( $result->{stdout}, "--ignore Legacy::\n--ignore Soap::\n", 'merges without repeating' );

    $result = run_perlc( '--repository', $repo, '--config-list' );
    is( $result->{exit},   0,                                      '--config-list exits 0' );
    is( $result->{stdout}, "--ignore Legacy::\n--ignore Soap::\n", 'lists the defaults' );

    $result = run_perlc( '--repository', $repo, '--config-delete', '--ignore', 'Soap::' );
    is( $result->{exit},   0,                     '--config-delete exits 0' ) or diag $result->{stderr};
    is( $result->{stdout}, "--ignore Legacy::\n", 'only the given value is deleted' );

    $result = run_perlc( '--repository', $repo, '--config-delete', '--ignore', 'Soap::' );
    isnt( $result->{exit}, 0, 'deleting a value that is not saved is an error' );
    like( $result->{stderr}, qr/--ignore Soap:: is not saved/, 'explains why' );

    $result = run_perlc( '--repository', $repo, '--config-delete', '--ignore', 'Legacy::' );
    is( $result->{exit},                      0,       'deleting the last value exits 0' ) or diag $result->{stderr};
    is( $repo->child('.perlcrc')->slurp_utf8, $HEADER, 'and leaves only the header in the .perlcrc' );
};

subtest 'bare --config-add creates the .perlcrc' => sub {
    plan 6;

    my $repo = temp_dir('no_perlcrc');
    $repo->child('Foo.pm')->spew_utf8( $files{'Foo.pm'} );

    my $result = run_perlc( '--repository', $repo, '--config-add' );
    is( $result->{exit},   0,  'exits 0 with nothing to save' ) or diag $result->{stderr};
    is( $result->{stdout}, '', 'prints the empty defaults' );
    ok( App::perlc::Perlcrc->is_in_dir($repo), 'the directory is now a repository' );
    is( $repo->child('.perlcrc')->slurp_utf8, $HEADER, 'with only the header in the .perlcrc' );

    $result = run_perlc( '--repository', $repo, '--config-list' );
    is( $result->{exit},   0,  'a .perlcrc of only comments loads' ) or diag $result->{stderr};
    is( $result->{stdout}, '', 'with nothing saved' );
};

subtest 'unsavable options are rejected' => sub {
    plan 2;

    my $repo   = make_repo( \%files );
    my $result = run_perlc( '--repository', $repo, '--config-add', '--ignore', 'Foo', '--verbose' );

    isnt( $result->{exit}, 0, 'non-zero exit' );
    like( $result->{stderr}, qr/--verbose cannot be saved/, 'explains why' );
};

subtest 'invalid options are not saved' => sub {
    plan 2;

    my $repo   = make_repo( \%files );
    my $result = run_perlc( '--repository', $repo, '--config-add', '--ignore', 'Nope::' );

    isnt( $result->{exit}, 0, 'non-zero exit' );
    is( $repo->child('.perlcrc')->slurp_utf8, '', '.perlcrc is unchanged' );
};

subtest 'custom config options' => sub {
    plan 7;

    my $repo = make_repo( \%files );

    my $result = run_perlc( '--repository', $repo, '--config-add', '--config-option', 'no-soap', '--ignore', 'Soap::' );
    isnt( $result->{exit}, 0, 'a new config option requires a description' );
    like( $result->{stderr}, qr/--config-option no-soap is new, so requires a --config-description/, 'explains why' );

    $result = run_perlc(
        '--repository', $repo,                  '--config-add',          '--config-option',
        'no-soap',      '--config-description', 'Skip the Soap modules', '--ignore',
        'Soap::',
    );
    is( $result->{exit}, 0, 'saved with a description' ) or diag $result->{stderr};

    $result = run_perlc( '--repository', $repo, '--config-list' );
    is( $result->{stdout}, "--no-soap  # Skip the Soap modules\n    --ignore Soap::\n", 'listed with its options indented' );

    $result = run_perlc( '--repository', $repo, '--no-soap', '--test-script', '--name', "config_$$" );
    is( $result->{exit}, 0, 'the custom option is accepted' ) or diag $result->{stderr};

    chomp( my $script_path = $result->{stdout} );
    my $script = Path::Tiny::path($script_path);
    my @used   = $script->slurp_utf8 =~ /^.* use (\S+) \(\);/mg;
    is( \@used, [qw(Foo Legacy::Old)], 'and applies its --ignore' );
    $script->remove;

    $result = run_perlc( '--repository', $repo, '--no-soa' );
    isnt( $result->{exit}, 0, 'must be given in full' );
};

subtest 'a config option with only a description' => sub {
    plan 2;

    my $repo   = make_repo( \%files );
    my $result = run_perlc( '--repository', $repo, '--config-add', '--config-option', 'testdb', '--config-description',
        'Point to the test db' );
    is( $result->{exit}, 0, 'saved without any options' ) or diag $result->{stderr};
    is( $repo->child('.perlcrc')->slurp_utf8,
        $HEADER . "---\ncustom_options:\n  testdb:\n    description: 'Point to the test db'\n",
        'saves no empty defaults'
      );
};

subtest 'invalid .perlcrc' => sub {
    plan 4;

    my $repo = make_repo( { %files, '.perlcrc' => "default_cli:\n  verbose: 1\n" } );

    my $result = run_perlc( '--repository', $repo );
    isnt( $result->{exit}, 0, 'non-zero exit' );
    like( $result->{stderr}, qr/has default_cli verbose, which cannot be saved/, 'names the field' );

    $repo->child('.perlcrc')->spew_utf8("surprise: {}\n");
    $result = run_perlc( '--repository', $repo );
    like( $result->{stderr}, qr/has unknown fields: surprise/, 'unknown top level field' );

    $repo->child('.perlcrc')->spew_utf8("dir: /tmp\n");
    $result = run_perlc( '--repository', $repo );
    like( $result->{stderr}, qr/has unknown fields: dir/, 'dir, where it was loaded from, is not a saved field' );
};
