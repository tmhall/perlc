#!/usr/bin/env perl

use strict;
use warnings;

use Test2::V0;

use FindBin qw($Bin);
use lib "$Bin/../lib", "$Bin/../../lib";

use Carp qw(confess);
use Path::Tiny qw(path);

use App::perlc::CLI;

use Local::PerlcTest qw(git_in has_git make_git_repo new_perlc temp_dir);

skip_all 'git is not available' if !has_git();

# Generated script's name, from the git checkout's dir and branch when no --name

# Each case checks out its branch in a new repo.  Suffix a template, DIR for the
# repo's dir name.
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
    my $name            = delete $case->{name}   // confess 'name is required';
    my $branch_template = delete $case->{branch} // confess 'branch is required';
    my $suffix_template = delete $case->{suffix} // confess 'suffix is required';

    confess "Unrecognized keys: @{[ keys %$case ]}" if keys %$case;

    subtest $name => sub {
        plan 1;

        my $repo = make_git_repo( { 'lib/Foo.pm' => "package Foo;\n1;\n" } );
        my $dir  = $repo->basename;

        ( my $branch = $branch_template ) =~ s/DIR/$dir/;
        ( my $want   = $suffix_template ) =~ s/DIR/$dir/;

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

    my $repo = make_git_repo( files => { 'lib/Foo.pm' => "package Foo;\n1;\n" }, separate_git_dir => 1 );
    git_in( $repo, qw(checkout -q -b feature) );

    is( suffix($repo), $repo->basename . '_feature', 'the dir and branch' );
};

subtest 'not a git checkout' => sub {
    plan 1;

    my $dir = temp_dir('not_a_repo');
    $dir->child('lib')->mkpath;

    is( suffix($dir), undef, 'none, so a random name is used' );
};

subtest '--name wins over the branch' => sub {
    plan 1;

    my $repo = make_git_repo( { 'lib/Foo.pm' => "package Foo;\n1;\n" } );
    git_in( $repo, qw(checkout -q -b feature) );

    is( suffix( $repo, qw(--name mine) ), 'mine', 'the given name' );
};

# Generated script's suffix for $repo, run with @argv
sub suffix {
    my ( $repo, @argv ) = @_;

    my $perlc = new_perlc( $repo->child('lib'), @argv );
    $perlc->cli_final( App::perlc::CLI->new_with_options( argv => \@argv ) );

    return $perlc->determine_script_suffix;
}
