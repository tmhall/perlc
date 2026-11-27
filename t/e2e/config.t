#!/usr/bin/env perl

use strict;
use warnings;

## no critic (RequireExtendedFormatting) the patterns match literal messages

use Test2::V0;

plan 12;

use Carp qw(confess);
use FindBin qw($Bin);
use lib "$Bin/../lib", "$Bin/../../lib";

use Local::PerlcTest qw(make_lib_dir run_perlc temp_dir);

my $HEADER = App::perlc::Perlcrc->HEADER;

# Namespaces of %files, which perlc config add saves
my $NAMESPACES = "namespaces:\n  - Foo\n  - Legacy::Old\n  - Soap::Slow\n";

my %files = (
    'Foo.pm'        => "package Foo;\nuse strict;\nuse warnings;\n1;\n",
    'Legacy/Old.pm' => "package Legacy::Old;\nuse strict;\nuse warnings;\n1;\n",
    'Soap/Slow.pm'  => "package Soap::Slow;\nuse strict;\nuse warnings;\n1;\n",
);

subtest 'defaults' => sub {
    plan 12;

    my $lib_dir = make_lib_dir( \%files );

    my $result = run_perlc( qw(config add), '--lib', $lib_dir, '--ignore', 'Legacy::' );
    is( $result->{exit},   0,                     'perlc config add exits 0' ) or diag $result->{stderr};
    is( $result->{stdout}, "--ignore Legacy::\n", 'prints what was saved' );
    like( $lib_dir->child('.perlcrc')->slurp_utf8, qr/ignore:\n\s+- 'Legacy::'/, 'saved as yaml, one value per line' );

    $result = run_perlc( qw(config add), '--lib', $lib_dir, '--ignore', 'Legacy::', '--ignore', 'Soap::' );
    is( $result->{stdout}, "--ignore Legacy::\n--ignore Soap::\n", 'merges without repeating' );

    $result = run_perlc( qw(config list), '--lib', $lib_dir );
    is( $result->{exit},   0,                                      'perlc config list exits 0' );
    is( $result->{stdout}, "--ignore Legacy::\n--ignore Soap::\n", 'lists the defaults' );

    $result = run_perlc( qw(config delete), '--lib', $lib_dir, '--ignore', 'Soap::' );
    is( $result->{exit},   0,                     'perlc config delete exits 0' ) or diag $result->{stderr};
    is( $result->{stdout}, "--ignore Legacy::\n", 'only the given value is deleted' );

    $result = run_perlc( qw(config delete), '--lib', $lib_dir, '--ignore', 'Soap::' );
    isnt( $result->{exit}, 0, 'deleting a value that is not saved is an error' );
    like( $result->{stderr}, qr/--ignore Soap:: is not saved/, 'explains why' );

    $result = run_perlc( qw(config delete), '--lib', $lib_dir, '--ignore', 'Legacy::' );
    is( $result->{exit}, 0, 'deleting the last value exits 0' ) or diag $result->{stderr};
    is( $lib_dir->child('.perlcrc')->slurp_utf8,
        "$HEADER---\n$NAMESPACES", 'and leaves only the header and namespaces in the .perlcrc' );
};

subtest 'bare perlc config add creates the .perlcrc' => sub {
    plan 6;

    my $lib_dir = temp_dir('no_perlcrc');
    $lib_dir->child('Foo.pm')->spew_utf8( $files{'Foo.pm'} );

    my $result = run_perlc( qw(config add), '--lib', $lib_dir );
    is( $result->{exit},   0,  'exits 0 with nothing to save' ) or diag $result->{stderr};
    is( $result->{stdout}, '', 'prints the empty defaults' );
    ok( App::perlc::Perlcrc->new( dir => $lib_dir )->path->exists, 'the directory is now marked for perlc to find' );
    is( $lib_dir->child('.perlcrc')->slurp_utf8,
        "$HEADER---\nnamespaces:\n  - Foo\n",
        'with only the header and namespaces in the .perlcrc'
      );

    $result = run_perlc( qw(config list), '--lib', $lib_dir );
    is( $result->{exit},   0,  'the .perlcrc loads' ) or diag $result->{stderr};
    is( $result->{stdout}, '', 'with nothing saved' );
};

subtest 'unsavable options are rejected' => sub {
    plan 6;

    my $lib_dir = make_lib_dir( \%files );
    my $result  = run_perlc( qw(config add), '--lib', $lib_dir, '--ignore', 'Foo', '--verbose' );

    isnt( $result->{exit}, 0, 'config add: non-zero exit' );
    like( $result->{stderr}, qr/--verbose cannot be saved/, 'config add: explains why' );

    $result = run_perlc( qw(config add no-soap), '--lib', $lib_dir, '--description', 'Skip Soap', '--ignore', 'Soap::' );
    is( $result->{exit}, 0, 'a custom option is saved' );

    $result = run_perlc( qw(config delete no-soap), '--lib', $lib_dir, '--verbose' );
    isnt( $result->{exit}, 0, 'config delete <name>: non-zero exit' );
    like( $result->{stderr}, qr/--verbose cannot be saved/, 'config delete <name>: explains why' );

    $result = run_perlc( qw(config list no-soap), '--lib', $lib_dir );
    is( $result->{stdout}, "--no-soap  # Skip Soap\n    --ignore Soap::\n", 'the custom option is kept' );
};

subtest 'invalid options are not saved' => sub {
    plan 2;

    my $lib_dir = make_lib_dir( \%files );
    my $result  = run_perlc( qw(config add), '--lib', $lib_dir, '--ignore', 'Nope::' );

    isnt( $result->{exit}, 0, 'non-zero exit' );
    is( $lib_dir->child('.perlcrc')->slurp_utf8, '', '.perlcrc is unchanged' );
};

subtest 'custom options' => sub {
    plan 8;

    my $lib_dir = make_lib_dir( \%files );

    my $result = run_perlc( qw(config add no-soap), '--lib', $lib_dir, '--ignore', 'Soap::' );
    isnt( $result->{exit}, 0, 'a new custom option requires a description' );
    like( $result->{stderr}, qr/The custom option no-soap is new, so needs a --description\./, 'explains why' );

    $result
        = run_perlc( qw(config add no-soap), '--lib', $lib_dir, '--description', 'Skip the Soap modules', '--ignore', 'Soap::' );
    is( $result->{exit}, 0, 'saved with a description' ) or diag $result->{stderr};

    $result = run_perlc( qw(config list), '--lib', $lib_dir );
    is( $result->{stdout}, "--no-soap  # Skip the Soap modules\n    --ignore Soap::\n", 'listed with its options indented' );

    $result = run_perlc( '--lib', $lib_dir, '--no-soap', '--script-only', '--script-id', "config_$$" );
    is( $result->{exit}, 0, 'the custom option is accepted' ) or diag $result->{stderr};

    chomp( my $script_path = $result->{stdout} );
    my $script = Path::Tiny::path($script_path);
    my @used   = $script->slurp_utf8 =~ /^.* use (\S+) \(\);/mg;
    is( \@used, [qw(Foo Legacy::Old)], 'and applies its --ignore' );
    $script->remove;

    $result = run_perlc( '--lib', $lib_dir, '--no-soa' );
    isnt( $result->{exit}, 0, 'must be given in full' );
    like( $result->{stderr}, qr/^Saved custom options: --no-soap$/m, 'listing the custom options saved' );
};

subtest 'a custom option that takes a value' => sub {
    plan 16;

    my $lib_dir = make_lib_dir( \%files );

    my $result = run_perlc(
        qw(config add skip=NAMESPACE),
        '--lib',    $lib_dir, '--description', 'Skip a namespace',
        '--ignore', 'NAMESPACE::'
    );
    is( $result->{exit},   0, 'saved, though NAMESPACE:: matches nothing' ) or diag $result->{stderr};
    is( $result->{stdout}, "--skip=NAMESPACE  # Skip a namespace\n    --ignore NAMESPACE::\n", 'listed as taking a value' );

    $result = run_script_only( $lib_dir, '--skip', 'Soap', '--skip', 'Legacy' );
    is( $result->{exit}, 0,       'given twice' );
    is( $result->{used}, ['Foo'], 'fills in each value, each use merged separately' );

    $result = run_perlc( '--lib', $lib_dir, '--skip', 'Nope' );
    is( $result->{exit}, 2, 'a value filled in is checked' );
    like( $result->{stderr}, qr/\A--ignore Nope:: does not match anything/, 'as if given itself' );

    $result = run_perlc( '--lib', $lib_dir, '--skip' );
    is( $result->{exit}, 2, 'the value is required' );
    like( $result->{stderr}, qr/\AOption skip requires an argument\n.*Saved custom options: --skip=NAMESPACE\n/s, 'says so' );

    $result = run_perlc( qw(config add skip), '--lib', $lib_dir, '--ignore', 'Foo' );
    is( $result->{stdout},
        "--skip=NAMESPACE  # Skip a namespace\n    --ignore NAMESPACE::\n    --ignore Foo\n",
        'the plain name adds to it as saved'
      );

    $result = run_perlc( qw(config add skip=PACKAGE), '--lib', $lib_dir, '--ignore', 'PACKAGE' );
    is( $result->{exit}, 2, 'its value token is set only when created' );
    my $expected_message = 'The custom option skip is saved as --skip=NAMESPACE.  To change that, delete it and add it again.';
    like( $result->{stderr}, qr/\A\Q$expected_message\E/, 'says how to change it' );

    $result = run_perlc( qw(config add skip=NAMESPACE), '--lib', $lib_dir, '--ignore', 'NAMESPACE' );
    is( $result->{stdout},
        "--skip=NAMESPACE  # Skip a namespace\n    --ignore NAMESPACE::\n    --ignore Foo\n    --ignore NAMESPACE\n",
        'the same value token again adds to it'
      );

    $result
        = run_perlc( qw(config delete skip=NAMESPACE), '--lib', $lib_dir, '--ignore', 'NAMESPACE::', '--ignore', 'NAMESPACE' );
    is( $result->{exit},   0,                                                          'deleting every use of the value token' );
    is( $result->{stdout}, "--skip=NAMESPACE  # Skip a namespace\n    --ignore Foo\n", 'is allowed' );

    $result = run_perlc(
        qw(config add shuffle=SEED),
        '--lib',    $lib_dir, '--description', 'Shuffle with a seed',
        '--plugin', 'App::perlc::Plugin::NotThere=SEED'
    );
    like( $result->{stderr}, qr/\ACould not load --plugin App::perlc::Plugin::NotThere:/, 'a plugin is still loaded when saved' );

    run_perlc(
        qw(config add shuffle=SEED),
        '--lib',    $lib_dir, '--description', 'Shuffle with a seed',
        '--plugin', 'App::perlc::Plugin::SortShuffle=SEED'
    );
    $result = run_perlc( '--lib', $lib_dir, '--shuffle', 'x' );
    like( $result->{stderr}, qr/the seed must be a whole number/, 'but its configuration is checked once filled in' );
};

subtest 'a custom option with only a description' => sub {
    plan 2;

    my $lib_dir = make_lib_dir( \%files );
    my $result  = run_perlc( qw(config add testdb), '--lib', $lib_dir, '--description', 'Point to the test db' );
    is( $result->{exit}, 0, 'saved without any options' ) or diag $result->{stderr};
    is( $lib_dir->child('.perlcrc')->slurp_utf8,
        $HEADER . "---\ncustom_options:\n  -\n    description: 'Point to the test db'\n    name: testdb\n" . $NAMESPACES,
        'saves no empty defaults'
      );
};

subtest 'custom options are saved sorted by name' => sub {
    plan 1;

    my $lib_dir = make_lib_dir( \%files );
    run_perlc( qw(config add zeta),  '--lib', $lib_dir, '--description', 'Last' );
    run_perlc( qw(config add alpha), '--lib', $lib_dir, '--description', 'First' );

    my @saved_names = $lib_dir->child('.perlcrc')->slurp_utf8 =~ /^    name: (\S+)$/mg;
    is( \@saved_names, [qw(alpha zeta)], 'whatever order they were added in' );
};

subtest 'a custom option named after the action' => sub {
    plan 8;

    my $lib_dir = make_lib_dir( \%files );

    run_perlc( qw(config add no-soap), '--lib', $lib_dir, '--description', 'Skip the Soap modules', '--ignore', 'Soap::' );
    run_perlc( qw(config add no-soap), '--lib', $lib_dir, '--ignore',      'Legacy::' );
    run_perlc( qw(config add testdb),  '--lib', $lib_dir, '--description', 'Point to the test db' );

    my $result = run_perlc( qw(config list no-soap), '--lib', $lib_dir );
    is( $result->{exit}, 0, 'perlc config list <name> exits 0' ) or diag $result->{stderr};
    is( $result->{stdout},
        "--no-soap  # Skip the Soap modules\n    --ignore Soap::\n    --ignore Legacy::\n",
        'lists only that custom option'
      );

    $result = run_perlc( qw(config delete no-soap), '--lib', $lib_dir, '--ignore', 'Legacy::' );
    is( $result->{exit},   0, 'perlc config delete <name> with options exits 0' ) or diag $result->{stderr};
    is( $result->{stdout}, "--no-soap  # Skip the Soap modules\n    --ignore Soap::\n", 'deletes only the given value' );

    $result = run_perlc( qw(config delete no-soap), '--lib', $lib_dir );
    is( $result->{exit},   0, 'perlc config delete <name> alone exits 0' ) or diag $result->{stderr};
    is( $result->{stdout}, "--testdb  # Point to the test db\n", 'deletes the whole custom option' );

    $result = run_perlc( 'config', '--lib', $lib_dir );
    is( $result->{exit},   0,                                    'perlc config alone exits 0' ) or diag $result->{stderr};
    is( $result->{stdout}, "--testdb  # Point to the test db\n", 'and lists everything saved' );
};

subtest 'mistakes in a config subcommand are explained' => sub {
    my @cases = (
        {   test_name        => 'an unknown action',
            args             => [qw(config frob)],
            expected_message => 'Unknown config action: frob.  It may be add, delete or list.',
        },
        {   test_name        => 'a name given with dashes',
            args             => [qw(config add --no-soap)],
            expected_message => "Unknown argument: --no-soap\n"
                . "A custom option is named without dashes, right after the action: perlc config add no-soap\n",
        },
        {   test_name        => 'a name taking a value given with dashes',
            args             => [qw(config add --db=DATABASE)],
            expected_message => "Unknown argument: --db=DATABASE\n"
                . "A custom option is named without dashes, right after the action: perlc config add db=DATABASE\n",
        },
        {   test_name        => 'a value token that is not all caps',
            args             => [qw(config add db=database --description x)],
            expected_message => 'In db=database, the value token must be an all-caps word, such as VALUE.',
        },
        {   test_name        => 'a value token left out',
            args             => [qw(config add db= --description x)],
            expected_message => 'In db=, the value token must be an all-caps word, such as VALUE.',
        },
        {   test_name        => 'a value token no option saved uses, as when mistyped',
            args             => [ qw(config add db=DATABASE --description x --env-override-json), q({"DB":"DATBASE"}) ],
            expected_message => 'No option saved behind --db=DATABASE uses DATABASE.',
        },
        {   test_name        => 'a value token no option saved uses, before a plugin checks the mistyped one',
            args             => [ qw(config add rnd=SEED --description x --plugin), 'App::perlc::Plugin::SortShuffle=SEDE' ],
            expected_message => 'No option saved behind --rnd=SEED uses SEED.',
        },
        {   test_name        => 'a name after the options',
            args             => [qw(config add --ignore Foo no-soap)],
            expected_message => "Unknown argument: no-soap\n",
        },
        {   test_name        => 'a --description without a name',
            args             => [qw(config add --description x)],
            expected_message => '--description is only for perlc config add <name>.',
        },
        {   test_name        => 'a --description when compile checking',
            args             => [qw(--description x)],
            expected_message => '--description is only for perlc config add <name>.',
        },
        {   test_name        => 'listing a custom option that is not saved',
            args             => [qw(config list nope)],
            expected_message => 'The custom option nope is not saved.',
        },
        {   test_name        => 'deleting a custom option that is not saved',
            args             => [qw(config delete nope)],
            expected_message => 'The custom option nope is not saved.',
        },
        {   test_name        => 'a custom option named config',
            args             => [qw(config add config --description x)],
            expected_message => 'The custom option config conflicts with the perlc config subcommand.',
        },
        {   test_name        => 'a custom option named for an abbreviation of an option',
            args             => [qw(config add verb --description x)],
            expected_message => 'The custom option verb conflicts with the existing --verbose.',
        },
        {   test_name        => 'deleting nothing',
            args             => [qw(config delete)],
            expected_message => 'perlc config delete needs a custom option name, or at least one of: --env-override-json, ',
        },
        {   test_name        => 'the subcommand after an option',
            args             => [qw(--verbose config add)],
            expected_message => "Unknown argument: config\n"
                . "Unknown argument: add\n"
                . "The config subcommand comes first: perlc config ...\n",
        },
    );

    plan 2 * @cases;

    my $lib_dir = make_lib_dir( \%files );

    for my $case (@cases) {
        my $test_name        = delete $case->{test_name}        // confess 'test_name is required';
        my $args             = delete $case->{args}             // confess 'args is required';
        my $expected_message = delete $case->{expected_message} // confess 'expected_message is required';

        confess "Unrecognized keys: @{[ keys %$case ]}" if keys %$case;

        my $result = run_perlc( @$args, '--lib', $lib_dir );

        is( $result->{exit}, 2, "$test_name: is a usage error" );
        like( $result->{stderr}, qr/\A\Q$expected_message\E/, "$test_name: says why" );
    }
};

subtest 'namespaces' => sub {
    plan 13;

    my $lib_dir = make_lib_dir( \%files );

    my $result = run_script_only($lib_dir);
    is( $result->{exit},   0, 'a .perlcrc without namespaces still loads' ) or diag $result->{stderr};
    is( $result->{stderr}, out_of_date( $lib_dir, 'it saves no namespaces' ), 'and is out of date, saying how to update it' );

    $result = run_perlc( qw(config list), '--lib', $lib_dir );
    is( $result->{stderr}, '', 'only when compile checking, not for a config action' );

    $result = run_perlc( qw(config add), '--lib', $lib_dir );
    is( $result->{exit},                         0,  'perlc config add exits 0' ) or diag $result->{stderr};
    is( $result->{stderr},                       '', 'without the warning, as it saves them' );
    is( $lib_dir->child('.perlcrc')->slurp_utf8, "$HEADER---\n$NAMESPACES", 'saves the namespaces observed' );

    $result = run_script_only($lib_dir);
    is( $result->{stderr}, '', 'no warning once they match' );

    $lib_dir->child( 'New', 'Thing.pm' )->touchpath->spew_utf8("package New::Thing;\n1;\n");
    $lib_dir->child('Legacy')->remove_tree;

    $result = run_script_only($lib_dir);
    is( $result->{stderr},
        out_of_date(
            $lib_dir,
            'it is for Foo, Legacy::Old and Soap::Slow, but the directory also holds New::Thing, and does not hold Legacy::Old'
        ),
        'a namespace added, and one removed'
      );

    $lib_dir->child( 'Foo', 'Bar.pm' )->touchpath->spew_utf8("package Foo::Bar;\n1;\n");

    my $stderr_before = $result->{stderr};
    $result = run_script_only($lib_dir);
    is( $result->{stderr}, $stderr_before, 'a module within a namespace saved changes nothing' );

    $result = run_perlc( qw(config add testdb), '--lib', $lib_dir, '--description', 'Point to the test db' );
    is( $result->{exit}, 0, 'perlc config add with a custom option exits 0' ) or diag $result->{stderr};
    like(
        $lib_dir->child('.perlcrc')->slurp_utf8,
        qr/^namespaces:\n  - Foo\n  - New::Thing\n  - Soap::Slow\n\z/m,
        'and replaces those saved with those observed too'
    );

    my $no_perlcrc = temp_dir('no_perlcrc');
    $no_perlcrc->child('Foo.pm')->spew_utf8( $files{'Foo.pm'} );

    $result = run_script_only($no_perlcrc);
    is( $result->{exit},   0,  'a lib directory without a .perlcrc' ) or diag $result->{stderr};
    is( $result->{stderr}, '', 'has nothing saved to be out of date' );
};

subtest 'invalid .perlcrc' => sub {
    plan 6;

    my $lib_dir = make_lib_dir( { %files, '.perlcrc' => "default_cli:\n  verbose: 1\n" } );

    my $result = run_perlc( '--lib', $lib_dir );
    isnt( $result->{exit}, 0, 'non-zero exit' );
    like( $result->{stderr}, qr/has default_cli verbose, which cannot be saved/, 'names the field' );

    $lib_dir->child('.perlcrc')->spew_utf8("surprise: {}\n");
    $result = run_perlc( '--lib', $lib_dir );
    like( $result->{stderr}, qr/has unknown fields: surprise/, 'unknown top level field' );

    $lib_dir->child('.perlcrc')->spew_utf8("dir: /tmp\n");
    $result = run_perlc( '--lib', $lib_dir );
    like( $result->{stderr}, qr/has unknown fields: dir/, 'dir, where it was loaded from, is not a saved field' );

    $lib_dir->child('.perlcrc')->spew_utf8("namespaces: Foo\n");
    $result = run_perlc( '--lib', $lib_dir );
    like( $result->{stderr}, qr/must have namespaces as a list of package names/, 'namespaces that are not a list' );

    $lib_dir->child('.perlcrc')->spew_utf8("namespaces:\n  - 'Foo::'\n");
    $result = run_perlc( '--lib', $lib_dir );
    like( $result->{stderr}, qr/must have namespaces as a list of package names/, 'a namespace that is not a package name' );
};

# Warning that $lib_dir's .perlcrc is out of date, as $reason
sub out_of_date {
    my ( $lib_dir, $reason ) = @_;

    return "The .perlcrc in $lib_dir is out of date, as $reason.\n" . "Run perlc config add --lib $lib_dir to update it.\n\n";
}

# run_perlc on $lib_dir, given @args, up to building the generated script, which
# is removed.  Result also has used: the packages the script uses
sub run_script_only {
    my ( $lib_dir, @args ) = @_;

    my $result = run_perlc( '--lib', $lib_dir, @args, '--script-only', '--script-id', "config_$$" );

    chomp( my $script_path = $result->{stdout} );

    if ( length $script_path ) {
        my $script = Path::Tiny::path($script_path);
        $result->{used} = [ $script->slurp_utf8 =~ /^.* use (\S+) \(\);/mg ];
        $script->remove;
    }

    return $result;
}
