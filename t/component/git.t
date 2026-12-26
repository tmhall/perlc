#!/usr/bin/env perl

use strict;
use warnings;

use Test2::V0;

use FindBin qw($Bin);
use lib "$Bin/../lib", "$Bin/../../lib";

use Capture::Tiny qw(capture_stderr);

use App::perlc::Git;
use App::perlc::Path qw(path);

use Local::NamedArgs;
use Local::PerlcTest qw(git_in has_git make_git_repo temp_dir);

skip_all 'git is not available' if !has_git();

plan 4;

subtest is_root => sub {
    plan 4;

    my $repo = make_git_repo( { 'lib/Foo.pm' => "package Foo;\n1;\n" } );
    ok( App::perlc::Git->is_root($repo),                  'the directory with the .git' );
    ok( !App::perlc::Git->is_root( $repo->child('lib') ), 'not a directory within it' );

    my $worktree = make_git_repo( separate_git_dir => 1 );
    ok( -f $worktree->child('.git'),         'a .git file, as in a worktree or submodule' );
    ok( App::perlc::Git->is_root($worktree), 'is a root' );
};

subtest pm_files => sub {
    plan 2;

    my $repo = make_git_repo(
        {   'lib/Foo.pm'     => "package Foo;\n1;\n",
            'lib/Foo/Bar.pm' => "package Foo::Bar;\n1;\n",
            'bin/foo'        => "1;\n",
        }
    );
    $repo->child( 'lib', 'Untracked.pm' )->spew_utf8("package Untracked;\n1;\n");

    is( [ sort( App::perlc::Git->new( root => $repo )->pm_files ) ],
        [ 'lib/Foo.pm', 'lib/Foo/Bar.pm' ],
        'only the tracked .pm files'
      );

    my $not_a_repo = temp_dir('not_a_repo');
    my @files;
    capture_stderr { @files = App::perlc::Git->new( root => $not_a_repo )->pm_files };
    is( \@files, [], 'none when git cannot list them' );
};

subtest lib_dirs => sub {
    # The lib directory with the most modules is last by name, so the order shows
    my @cases = (
        {   name  => 'more than half of the modules in one directory',
            files => {
                'a/lib/A.pm'  => "package A;\n1;\n",
                'b/lib/B.pm'  => "package B;\n1;\n",
                'b/lib/B2.pm' => "package B2;\n1;\n",
            },
            expected_lib_dirs => ['b/lib'],
        },
        {   name  => 'exactly half of the modules in one directory',
            files => {
                'a/lib/A.pm'  => "package A;\n1;\n",
                'b/lib/B.pm'  => "package B;\n1;\n",
                'c/lib/C.pm'  => "package C;\n1;\n",
                'c/lib/C2.pm' => "package C2;\n1;\n",
            },
            expected_lib_dirs => [ 'c/lib', 'a/lib', 'b/lib' ],
        },
        {   name  => 'less than half of the modules in any directory',
            files => {
                'a/lib/A.pm'  => "package A;\n1;\n",
                'b/lib/B.pm'  => "package B;\n1;\n",
                'c/lib/C.pm'  => "package C;\n1;\n",
                'd/lib/D.pm'  => "package D;\n1;\n",
                'd/lib/D2.pm' => "package D2;\n1;\n",
            },
            expected_lib_dirs => [ 'd/lib', 'a/lib', 'b/lib', 'c/lib' ],
        },
        {   name  => 'a module in t/lib, not counted',
            files => {
                'lib/Foo.pm'      => "package Foo;\n1;\n",
                't/lib/Helper.pm' => "package Helper;\n1;\n",
            },
            expected_lib_dirs => ['lib'],
        },
        {   name              => 'no modules',
            files             => { 'bin/foo' => "1;\n" },
            expected_lib_dirs => [],
        },
    );

    plan scalar @cases;

    for my $case (@cases) {
        my $args              = Local::NamedArgs->new(%$case);
        my $name              = $args->get_r('name');
        my $files             = $args->get_r('files');
        my $expected_lib_dirs = $args->get_r('expected_lib_dirs');

        $args->done;

        my $repo = make_git_repo($files);
        my $git  = App::perlc::Git->new( root => $repo );

        is( [ $git->lib_dirs ], [ map { $repo->child($_) } @$expected_lib_dirs ], $name );
    }
};

subtest branch => sub {
    plan 4;

    my $repo = make_git_repo( { 'lib/Foo.pm' => "package Foo;\n1;\n" } );
    my $git  = App::perlc::Git->new( root => $repo );
    is( $git->branch, 'main', 'the branch, before any commit' );

    git_in( $repo, qw(checkout -q -b feature/foo) );
    is( $git->branch, 'feature/foo', 'a branch with a slash, as given' );

    git_in( $repo, qw(commit -q -m init) );
    git_in( $repo, qw(checkout -q --detach) );
    is( [ $git->branch ], [], 'none when HEAD is detached' );

    my $worktree = make_git_repo( separate_git_dir => 1 );
    is( App::perlc::Git->new( root => $worktree )->branch, 'main', 'from a .git file' );
};
