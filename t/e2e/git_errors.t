#!/usr/bin/env perl

use strict;
use warnings;

use Test2::V0;

use FindBin qw($Bin);
use lib "$Bin/../lib", "$Bin/../../lib";

use Local::NamedArgs;
use Local::PerlcTest qw(
    has_git
    run_perlc
    run_perlc_in
    temp_dir
);

plan 2;

# git's errors, when it can't run or refuses the repository

my $PATH_WITHOUT_GIT = temp_dir('empty')->stringify;

subtest 'a lib directory with a .perlcrc: git only names the script' => sub {
    my @cases = (
        {   name            => 'git missing',
            path            => $PATH_WITHOUT_GIT,
            expected_stderr => qr{\A Can't [ ] exec [ ] "git"}x,
        },
        {   name            => 'git refuses the repository',
            path            => $ENV{PATH},
            expected_stderr => qr{\A fatal: }x,
        },
    );

    plan 2 * @cases;

    for my $case (@cases) {
        my $args            = Local::NamedArgs->new(%$case);
        my $name            = $args->get_r('name');
        my $path            = $args->get_r('path');
        my $expected_stderr = $args->get_r('expected_stderr');

        $args->done;

        my $repo = make_refused_repo( '.perlcrc' => "---\nnamespaces:\n  - Foo\n" );

        local $ENV{PATH}   = $path;
        local $ENV{LC_ALL} = 'C';     # git's errors in English

        my $result = run_perlc( '--lib', $repo->child('lib') );

        is( $result->{exit}, 0, "$name: exits 0" );
        like( $result->{stderr}, $expected_stderr, "$name: shows the error" );
    }
};

subtest 'no .perlcrc: git finds the lib directory' => sub {
    skip_all 'git is not available' if !has_git();

    plan 2;

    my $repo = make_refused_repo();

    local $ENV{LC_ALL} = 'C';    # git's errors in English

    my $result = run_perlc_in($repo);

    is( $result->{exit}, 2, 'exits 2' );
    like( $result->{stderr}, qr{^ fatal: }xm, "git's error shows why" );
};

# Repository git refuses, its .git empty, as it refuses one another user owns.
# %lib_files: more files in its lib directory
sub make_refused_repo {
    my %lib_files = @_;

    my $repo = temp_dir('refused_repo');
    $repo->child('.git')->mkdir;

    my %files = ( 'Foo.pm' => "package Foo;\n1;\n", %lib_files );

    for my $file ( sort keys %files ) {
        $repo->child( 'lib', $file )->touchpath->spew_utf8( $files{$file} );
    }

    return $repo;
}
