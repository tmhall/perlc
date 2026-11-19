#!/usr/bin/env perl

use strict;
use warnings;

## no critic (RequireExtendedFormatting) the patterns match literal messages

use Test2::V0;

plan 8;

use FindBin qw($Bin);
use lib "$Bin/../lib", "$Bin/../../lib";

use Local::PerlcTest qw(make_repo run_perlc temp_dir);

my $HEADER = App::perlc::Perlcrc->HEADER;

# Namespaces of %files, which --config-add saves
my $NAMESPACES = "namespaces:\n  - Foo\n  - Legacy::Old\n  - Soap::Slow\n";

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
    is( $result->{exit}, 0, 'deleting the last value exits 0' ) or diag $result->{stderr};
    is( $repo->child('.perlcrc')->slurp_utf8,
        "$HEADER---\n$NAMESPACES", 'and leaves only the header and namespaces in the .perlcrc' );
};

subtest 'bare --config-add creates the .perlcrc' => sub {
    plan 6;

    my $repo = temp_dir('no_perlcrc');
    $repo->child('Foo.pm')->spew_utf8( $files{'Foo.pm'} );

    my $result = run_perlc( '--repository', $repo, '--config-add' );
    is( $result->{exit},   0,  'exits 0 with nothing to save' ) or diag $result->{stderr};
    is( $result->{stdout}, '', 'prints the empty defaults' );
    ok( App::perlc::Perlcrc->new( dir => $repo )->path->exists, 'the directory is now a repository' );
    is( $repo->child('.perlcrc')->slurp_utf8,
        "$HEADER---\nnamespaces:\n  - Foo\n",
        'with only the header and namespaces in the .perlcrc'
      );

    $result = run_perlc( '--repository', $repo, '--config-list' );
    is( $result->{exit},   0,  'the .perlcrc loads' ) or diag $result->{stderr};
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
        $HEADER . "---\ncustom_options:\n  testdb:\n    description: 'Point to the test db'\n" . $NAMESPACES,
        'saves no empty defaults'
      );
};

subtest 'namespaces' => sub {
    plan 13;

    my $repo = make_repo( \%files );

    my $result = run_test_script($repo);
    is( $result->{exit},   0, 'a .perlcrc without namespaces still loads' ) or diag $result->{stderr};
    is( $result->{stderr}, out_of_date( $repo, 'it saves no namespaces' ), 'and is out of date, saying how to update it' );

    $result = run_perlc( '--repository', $repo, '--config-list' );
    is( $result->{stderr}, '', 'only when compile checking, not for a config action' );

    $result = run_perlc( '--repository', $repo, '--config-add' );
    is( $result->{exit},                      0,                         '--config-add exits 0' ) or diag $result->{stderr};
    is( $result->{stderr},                    '',                        'without the warning, as it saves them' );
    is( $repo->child('.perlcrc')->slurp_utf8, "$HEADER---\n$NAMESPACES", 'saves the namespaces observed' );

    $result = run_test_script($repo);
    is( $result->{stderr}, '', 'no warning once they match' );

    $repo->child( 'New', 'Thing.pm' )->touchpath->spew_utf8("package New::Thing;\n1;\n");
    $repo->child('Legacy')->remove_tree;

    $result = run_test_script($repo);
    is( $result->{stderr},
        out_of_date(
            $repo,
            'it is for Foo, Legacy::Old and Soap::Slow, but the directory also holds New::Thing, and does not hold Legacy::Old'
        ),
        'a namespace added, and one removed'
      );

    $repo->child( 'Foo', 'Bar.pm' )->touchpath->spew_utf8("package Foo::Bar;\n1;\n");

    my $stderr_before = $result->{stderr};
    $result = run_test_script($repo);
    is( $result->{stderr}, $stderr_before, 'a module within a namespace saved changes nothing' );

    $result = run_perlc( '--repository', $repo, '--config-add', '--config-option', 'testdb', '--config-description',
        'Point to the test db' );
    is( $result->{exit}, 0, '--config-add with a --config-option exits 0' ) or diag $result->{stderr};
    like(
        $repo->child('.perlcrc')->slurp_utf8,
        qr/^namespaces:\n  - Foo\n  - New::Thing\n  - Soap::Slow\n\z/m,
        'and replaces those saved with those observed too'
    );

    my $no_perlcrc = temp_dir('no_perlcrc');
    $no_perlcrc->child('Foo.pm')->spew_utf8( $files{'Foo.pm'} );

    $result = run_test_script($no_perlcrc);
    is( $result->{exit},   0,  'a repository without a .perlcrc' ) or diag $result->{stderr};
    is( $result->{stderr}, '', 'has nothing saved to be out of date' );
};

subtest 'invalid .perlcrc' => sub {
    plan 6;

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

    $repo->child('.perlcrc')->spew_utf8("namespaces: Foo\n");
    $result = run_perlc( '--repository', $repo );
    like( $result->{stderr}, qr/must have namespaces as a list of package names/, 'namespaces that are not a list' );

    $repo->child('.perlcrc')->spew_utf8("namespaces:\n  - 'Foo::'\n");
    $result = run_perlc( '--repository', $repo );
    like( $result->{stderr}, qr/must have namespaces as a list of package names/, 'a namespace that is not a package name' );
};

# Warning that $repo's .perlcrc is out of date, as $reason
sub out_of_date {
    my ( $repo, $reason ) = @_;

    return "The .perlcrc in $repo is out of date, as $reason.\n" . "Run perlc --repository $repo --config-add to update it.\n\n";
}

# run_perlc on $repo up to building the test script, which is removed
sub run_test_script {
    my $repo = shift;

    my $result = run_perlc( '--repository', $repo, '--test-script', '--name', "config_$$" );

    chomp( my $script_path = $result->{stdout} );
    Path::Tiny::path($script_path)->remove if length $script_path;

    return $result;
}
