#!/usr/bin/env perl

use strict;
use warnings;

use Test2::V0;

use FindBin qw($Bin);
use lib "$Bin/../lib", "$Bin/../../lib";

use Path::Tiny qw(path);

use App::perlc::CLI;
use PerlcTest qw(git_in has_git make_git_repo new_perlc);

skip_all 'git is not available' if !has_git();

# The name of the generated script, from the git checkout's directory and
# branch when there is no --name

sub suffix {
    my ( $repo, @argv ) = @_;

    my $perlc = new_perlc( $repo->child('lib'), @argv );
    $perlc->cli_final( App::perlc::CLI->new_with_options( argv => \@argv ) );

    return $perlc->determine_script_suffix;
}

# Each case checks out its branch in a new repository.  The suffix is a
# template, with DIR standing for the repository's directory name.
my @cases = (
    { name => 'main is left out',        branch => 'main',        suffix => 'DIR' },
    { name => 'master is left out',      branch => 'master',      suffix => 'DIR' },
    { name => 'a feature branch',        branch => 'issue-68',    suffix => 'DIR_issue-68' },
    { name => 'a slash becomes a dash',  branch => 'feature/foo', suffix => 'DIR_feature-foo' },
    { name => 'dots and underscores',    branch => 'v1.2_rc',     suffix => 'DIR_v1.2_rc' },
    { name => 'a branch within the dir', branch => 'DIR',         suffix => 'DIR' },
);

plan @cases + 4;

for my $case (@cases) {
    subtest $case->{name} => sub {
        plan 1;

        my $repo = make_git_repo( { 'lib/Foo.pm' => "package Foo;\n1;\n" } );
        my $dir  = $repo->basename;

        ( my $branch = $case->{branch} ) =~ s/DIR/$dir/;
        ( my $want   = $case->{suffix} ) =~ s/DIR/$dir/;

        git_in( $repo, 'symbolic-ref', 'HEAD', "refs/heads/$branch" );

        is( suffix($repo), $want, "on $branch" );
    };
}

subtest 'a detached HEAD leaves out the branch' => sub {
    plan 1;

    my $repo = make_git_repo( { 'lib/Foo.pm' => "package Foo;\n1;\n" } );
    git_in( $repo, qw(checkout -q -b feature) );
    git_in( $repo, qw(commit -q -m init) );
    git_in( $repo, qw(checkout -q --detach) );

    is( suffix($repo), $repo->basename, 'the dir name alone' );
};

subtest 'a .git file, as in a worktree or submodule' => sub {
    plan 1;

    my $repo = make_git_repo( { 'lib/Foo.pm' => "package Foo;\n1;\n" }, separate_git_dir => 1 );
    git_in( $repo, qw(checkout -q -b feature) );

    is( suffix($repo), $repo->basename . '_feature', 'the dir and branch' );
};

subtest 'not a git checkout' => sub {
    plan 1;

    my $dir = Path::Tiny->tempdir( TEMPLATE => 'perlc_test_XXXXXX' );
    $dir->child('lib')->mkpath;

    is( suffix($dir), undef, 'none, so a random name is used' );
};

subtest '--name wins over the branch' => sub {
    plan 1;

    my $repo = make_git_repo( { 'lib/Foo.pm' => "package Foo;\n1;\n" } );
    git_in( $repo, qw(checkout -q -b feature) );

    is( suffix( $repo, qw(--name mine) ), 'mine', 'the given name' );
};
