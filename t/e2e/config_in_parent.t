#!/usr/bin/env perl

use strict;
use warnings;

use Test2::V0;

plan 6;

use FindBin qw($Bin);
use lib "$Bin/../lib", "$Bin/../../lib";

use Local::NamedArgs;
use Local::PerlcTest qw(
    has_git
    make_git_repo
    run_perlc_in
    temp_dir
);

# Where perlc config add saves the .perlcrc: beside the lib dir or in it, and moving it
# from one to the other.  In expected errors, ROOT is the dir each case is in.

my $FOO = "package Foo;\nuse strict;\nuse warnings;\n1;\n";

my $IN_PARENT = "lib_dir: lib\n";
my $IN_LIB    = "lib_dir: .\n";

subtest 'perlc config add' => sub {
    my @cases = (
        {   test_name      => 'a new one goes in the parent',
            files          => {},
            args           => [],
            expected_files => { '.perlcrc' => $IN_PARENT },
        },
        {   test_name      => 'a new one, --config-in-lib',
            files          => {},
            args           => ['--config-in-lib'],
            expected_files => { 'lib/.perlcrc' => $IN_LIB },
        },
        {   test_name      => 'one in the lib directory stays there, and now says so',
            files          => { 'lib/.perlcrc' => '' },
            args           => [],
            expected_files => { 'lib/.perlcrc' => $IN_LIB },
        },
        {   test_name      => 'one in the parent stays there',
            files          => { '.perlcrc' => $IN_PARENT },
            args           => [],
            expected_files => { '.perlcrc' => $IN_PARENT },
        },
        {   test_name      => '--config-in-parent moves one from the lib directory',
            files          => { 'lib/.perlcrc' => '' },
            args           => ['--config-in-parent'],
            expected_files => { '.perlcrc' => $IN_PARENT },
        },
        {   test_name      => '--config-in-lib moves one from the parent',
            files          => { '.perlcrc' => $IN_PARENT },
            args           => ['--config-in-lib'],
            expected_files => { 'lib/.perlcrc' => $IN_LIB },
        },
        {   test_name      => '--config-in-lib keeps one already there',
            files          => { 'lib/.perlcrc' => '' },
            args           => ['--config-in-lib'],
            expected_files => { 'lib/.perlcrc' => $IN_LIB },
        },
        {   test_name      => '--config-in-parent keeps one already there',
            files          => { '.perlcrc' => $IN_PARENT },
            args           => ['--config-in-parent'],
            expected_files => { '.perlcrc' => $IN_PARENT },
        },
    );

    plan 3 * @cases;

    for my $case (@cases) {
        my $args           = Local::NamedArgs->new(%$case);
        my $test_name      = $args->get_r('test_name');
        my $files          = $args->get_r('files');
        my $add_args       = $args->get_r('args');
        my $expected_files = $args->get_r('expected_files');

        $args->done;

        # An option saved already is kept
        my %files       = map { $_ => "$files->{$_}default_cli:\n  lib_print: 1\n" } keys %$files;
        my $default_cli = %files ? "  lib_print: '1'\n" : '';
        my $dir         = make_dir( { 'lib/Foo.pm' => $FOO, %files } );
        my $result      = run_perlc_in( $dir, qw(config add --script-id app --lib lib), @$add_args );
        my %found       = map { $_ => $dir->child($_)->slurp_utf8 } grep { $dir->child($_)->exists } '.perlcrc', 'lib/.perlcrc';
        my %expected_file
            = map { $_ => "---\ndefault_cli:\n$default_cli  script_id: app\n$expected_files->{$_}namespaces:\n  - Foo\n" }
            keys %$expected_files;
        s/\A(?:\#.*\n)+// for values %found;

        is( $result->{exit}, 0,               "$test_name: exits 0" ) or diag $result->{stderr};
        is( \%found,         \%expected_file, "$test_name: the only .perlcrc" );

        $result = run_perlc_in( $dir->child('lib'), qw(config list) );
        like( $result->{stdout}, qr/^--script-id[ ]app$/mx, "$test_name: found again" );
    }
};

subtest 'perlc config add, refused' => sub {
    my @cases = (
        {   test_name      => 'the parent has one for another lib directory',
            files          => { '.perlcrc' => "lib_dir: lib2\n", 'lib2/Foo.pm' => $FOO },
            args           => [qw(config add --lib lib)],
            expected_error => ".perlcrc is already for the lib directory lib2.\nTo save one in lib, give --config-in-lib",
        },
        {   test_name      => 'moving one to the parent, which has one for another lib directory',
            files          => { '.perlcrc' => "lib_dir: lib2\n", 'lib2/Foo.pm' => $FOO, 'lib/.perlcrc' => '' },
            args           => [qw(config add --lib lib --config-in-parent)],
            expected_error => ".perlcrc is already for the lib directory lib2.\nTo save one in lib, give --config-in-lib",
        },
        {   test_name      => 'the parent has one for a lib directory that is gone',
            files          => { '.perlcrc' => "lib_dir: lib2\n" },
            args           => [qw(config add --lib lib)],
            expected_error => "ROOT/.perlcrc is for the lib directory lib2, which is gone.\n"
                . 'Delete the file if it is out of date',
        },
        {   test_name      => 'both options',
            files          => {},
            args           => [qw(config add --lib lib --config-in-lib --config-in-parent)],
            expected_error => 'Give --config-in-lib or --config-in-parent, not both.',
        },
    );

    plan 3 * @cases;

    for my $case (@cases) {
        my $args           = Local::NamedArgs->new(%$case);
        my $test_name      = $args->get_r('test_name');
        my $files          = $args->get_r('files');
        my $perlc_args     = $args->get_r('args');
        my $expected_error = $args->get_r('expected_error');

        $args->done;

        my $dir    = make_dir( { 'lib/Foo.pm' => $FOO, %$files } );
        my $before = $dir->child('.perlcrc')->exists ? $dir->child('.perlcrc')->slurp_utf8 : undef;
        my $result = run_perlc_in( $dir, @$perlc_args );
        my $after  = $dir->child('.perlcrc')->exists ? $dir->child('.perlcrc')->slurp_utf8 : undef;

        ( my $stderr = $result->{stderr} ) =~ s/\Q$dir\E/ROOT/g;

        is( $result->{exit}, 2,                                                         "$test_name: is a usage error" );
        is( $stderr,         "$expected_error\n\nRun perlc config --help for usage.\n", "$test_name: says why" );
        is( $after,          $before,                                                   "$test_name: changes nothing" );
    }
};

subtest 'a second lib directory beside one the parent is for' => sub {
    plan 3;

    my $dir = make_dir( { '.perlcrc' => $IN_PARENT, 'lib/Foo.pm' => $FOO, 'lib2/Foo.pm' => $FOO } );

    my $result = run_perlc_in( $dir, qw(config add --lib lib2 --config-in-lib) );
    is( $result->{exit}, 0, '--config-in-lib saves it there' ) or diag $result->{stderr};

    for my $lib_dir (qw(lib lib2)) {
        $result = run_perlc_in( $dir->child($lib_dir), qw(--lib-print --script-only) );
        my ($lib_printed) = split /\n/, $result->{stdout};
        is( $lib_printed, $dir->child($lib_dir)->stringify, "from $lib_dir: $lib_dir is checked" );
    }
};

subtest 'a lib directory given as dots is saved by its name' => sub {
    my @cases = ( { lib_dir => '.', from => 'lib' }, { lib_dir => '..', from => 'lib/Foo' }, );

    plan 2 * @cases;

    for my $case (@cases) {
        my $args    = Local::NamedArgs->new(%$case);
        my $lib_dir = $args->get_r('lib_dir');
        my $from    = $args->get_r('from');

        $args->done;

        my $dir    = make_dir( { 'lib/Foo.pm' => $FOO, 'lib/Foo/Bar.pm' => "package Foo::Bar;\n1;\n" } );
        my $result = run_perlc_in( $dir->child($from), qw(config add --lib), $lib_dir );

        is( $result->{exit}, 0, "--lib $lib_dir: exits 0" ) or diag $result->{stderr};
        like( $dir->child('.perlcrc')->slurp_utf8, qr/^lib_dir:[ ]lib\n/mx, "--lib $lib_dir: saves lib" );
    }
};

# The search never goes above it, so a .perlcrc there would not be found
subtest 'a lib directory at the git root' => sub {
    skip_all 'git is not available' if !has_git();

    plan 4;

    my $repo = make_git_repo( { 'Foo.pm' => $FOO } )->realpath;

    my $result = run_perlc_in( $repo, qw(config add --config-in-parent) );
    is( $result->{exit}, 2, '--config-in-parent is a usage error' );
    like( $result->{stderr}, qr/^--config-in-parent:[ ]perlc[ ]never[ ]searches[ ]above[ ]\Q$repo\E,/x, 'says why' );

    $result = run_perlc_in( $repo, qw(config add) );
    is( $result->{exit}, 0, 'without it, perlc config add exits 0' ) or diag $result->{stderr};
    ok( $repo->child('.perlcrc')->exists, 'and saves it in the lib directory' );
};

# ../bin is beside the lib dir, but outside the dir the .perlcrc is in
subtest 'a relative path saved in the parent' => sub {
    plan 3;

    my $dir = make_dir(
        {   'lib/Foo.pm'       => $FOO,
            'bin/setup.pl'     => qq{\$ENV{PERLC_SETUP} = 'done'; print "setup done\\n"; 1;\n},
            'bin/print_env.pl' => qq{print 'print "env printed\\n";';\n},
            'other/file'       => '',
        }
    );

    my $result = run_perlc_in(
        $dir->child('other'),
        qw(config add --lib ../lib --setup-do ../bin/setup.pl --setup-eval-cmd),
        "$^X ../bin/print_env.pl"
    );
    is( $result->{exit}, 0, 'perlc config add exits 0' ) or diag $result->{stderr};

    $result = run_perlc_in( $dir->child('other') );
    is( $result->{exit}, 0, 'the compile check passes from another directory' ) or diag $result->{stderr};
    like(
        $result->{stdout},
        qr/setup[ ]done .* env[ ]printed|env[ ]printed .* setup[ ]done/xs,
        'each found from the lib directory'
    );
};

# New dir holding $files, each path mapped to its content
sub make_dir {
    my $files = shift;

    my $dir = temp_dir('config_in_parent')->realpath;

    for my $file ( sort keys %$files ) {
        $dir->child($file)->touchpath->spew_utf8( $files->{$file} );
    }

    return $dir;
}
