#!/usr/bin/env perl

use strict;
use warnings;

use Test2::V0;

plan 5;

use Config qw(%Config);
use File::Spec ();
use FindBin qw($Bin);
use lib "$Bin/../lib", "$Bin/../../lib";

use App::perlc::Path qw(path);

use Local::NamedArgs;
use Local::PerlcTest qw(
    has_git
    make_git_repo
    new_perlc
    skip_reason_for_making_symlinks
    temp_dir
);

# Where the search up from the cwd, without --lib, stops, and what it skips.
# The user who starts perlc shouldn't run what another user put above the cwd.
#
# An ordinary user can't make another user's file, but can link to one: the root
# dir, which root owns.  What only a change of owner shows is tested as root.

my $HOME_VARIABLE = $Config{osname} eq 'MSWin32' ? 'USERPROFILE' : 'HOME';

# Each in a tree of
#     lib/.perlcrc            beside the home dir
#     home/work/deep/
subtest 'the home directory' => sub {
    my @cases = (
        {   test_name => 'from below it, not above it',
            home      => 'home',
            from      => 'home/work/deep',
            expected  => [],
        },
        {   test_name => 'from it, not above it',
            home      => 'home',
            from      => 'home',
            expected  => [],
        },
        {   test_name => 'from below it, a lib directory in it',
            home      => 'home',
            lib       => 'home/lib',
            from      => 'home/work/deep',
            expected  => ['home/lib'],
        },
        {   test_name => 'from below it, itself the lib directory',
            home      => 'home',
            lib       => 'home',
            from      => 'home/work/deep',
            expected  => ['home'],
        },
        {   test_name => 'from above it, as without it',
            home      => 'home/work',
            from      => 'home',
            expected  => ['lib'],
        },
        {   test_name => 'missing, as without it',
            home      => 'missing',
            from      => 'home/work',
            expected  => ['lib'],
        },
        {   test_name => 'not set',
            home      => undef,
            from      => 'home/work',
            expected  => ['lib'],
        },
    );

    plan scalar @cases;

    for my $case (@cases) {
        my $args      = Local::NamedArgs->new(%$case);
        my $test_name = $args->get_r('test_name');
        my $home      = $args->get_o('home');
        my $lib       = $args->get_o('lib');
        my $from      = $args->get_r('from');
        my $expected  = $args->get_r('expected');

        $args->done;

        my $outer = make_tree();

        if ( defined $lib ) {
            $outer->child( $lib, '.perlcrc' )->touchpath;
        }

        local $ENV{$HOME_VARIABLE} = '';

        if ( defined $home ) {
            $ENV{$HOME_VARIABLE} = $outer->child($home)->stringify;    ## no critic (RequireLocalizedPunctuationVars) localized above
        } else {
            delete $ENV{$HOME_VARIABLE};
        }

        is( search( $outer->child($from) ), [ undef, real( map { $outer->child($_) } @$expected ) ], $test_name );
    }
};

subtest 'the home directory, given as a symlink' => sub {
    if ( my $skip_reason = skip_reason_for_making_symlinks() ) {
        skip_all $skip_reason;
    }

    plan 1;

    my $outer = make_tree();
    my $link  = $outer->child('home_link');
    symlink $outer->child('home'), $link or die "Unable to link $link: $!";

    local $ENV{$HOME_VARIABLE} = $link->stringify;

    is( search( $outer->child('home/work') ), [undef], 'is the directory it links to' );
};

subtest 'the home directory, given in another case on Windows' => sub {
    skip_all 'names differ by case' if $Config{osname} ne 'MSWin32';

    plan 1;

    my $outer = make_tree();

    local $ENV{$HOME_VARIABLE} = uc $outer->child('home');

    is( search( $outer->child('home/work') ), [undef], 'is the same directory' );
};

subtest q{another user's, by links to the root directory} => sub {
    if ( my $skip_reason = skip_reason_for_making_symlinks() || skip_reason_for_owning_root_dir() ) {
        skip_all $skip_reason;
    }

    plan 3;

    my $root_dir = File::Spec->rootdir;

    # The user running perlc owns the lib dir, but not the dir perlc starts in
    my $outer = make_tree();
    symlink $root_dir, $outer->child('started_in') or die "Unable to link to $root_dir: $!";
    is( search( $outer->child('started_in') ), [undef], 'stops at a directory whose owner is not that of the one started in' );

    # Found further up, so skipped, not stopped at
    $outer = make_tree();
    my $lib_dir = $outer->child('home/lib')->mkdir;
    symlink $root_dir, $lib_dir->child('.perlcrc') or die "Unable to link to $root_dir: $!";
    is( search( $outer->child('home/work') ), [ undef, real( $outer->child('lib') ) ], 'skips a .perlcrc' );

SKIP: {
        skip 'git is not available' if !has_git();

        # Skipped as a saved one, lib must not come back as the one holding the modules
        my $repo = make_git_repo( { 'lib/Foo.pm' => "package Foo;\n1;\n" } );
        symlink $root_dir, $repo->child('lib/.perlcrc') or die "Unable to link to $root_dir: $!";
        is( search($repo), [ real($repo) ], 'skips a .perlcrc in a git repository too' );
    }
};

# Each in a tree of
#     lib/.perlcrc
#     home/lib/.perlcrc       nearer, unless the case gives another lib
#     home/work/deep/
subtest q{another user's, as root} => sub {
    if ( my $skip_reason = skip_reason_for_changing_owner() ) {
        skip_all $skip_reason;
    }

    my @cases = (
        {   test_name => q{all another user's: their lib directory},
            others    => [ 'lib', 'lib/.perlcrc', 'home', 'home/lib', 'home/lib/.perlcrc', 'home/work', 'home/work/deep' ],
            expected  => ['home/lib'],
        },
        {   test_name => 'skips a lib directory',
            others    => ['home/lib'],
            expected  => ['lib'],
        },
        {   test_name => 'skips a .perlcrc',
            others    => ['home/lib/.perlcrc'],
            expected  => ['lib'],
        },
        {   test_name => 'skips a link to a .perlcrc',
            link      => 'home/lib/.perlcrc',
            others    => ['home/lib/.perlcrc'],
            expected  => ['lib'],
        },
        {   test_name => 'stops at a directory above',
            others    => ['home'],
            expected  => [],
        },
        {   test_name => 'stops below a directory, at the lib directory itself',
            lib       => 'home',
            others    => ['.'],
            expected  => ['home'],
        },
        {   test_name => 'stops below a directory, and skips a .perlcrc there',
            lib       => 'home',
            others    => [ '.', 'home/.perlcrc' ],
            expected  => [],
        },
    );

    plan scalar @cases;

    for my $case (@cases) {
        my $args      = Local::NamedArgs->new(%$case);
        my $test_name = $args->get_r('test_name');
        my $lib       = $args->get_o( 'lib', 'home/lib' );
        my $link      = $args->get_o('link');
        my $others    = $args->get_r('others');
        my $expected  = $args->get_r('expected');

        $args->done;

        my $outer = make_tree();
        $outer->child( $lib, '.perlcrc' )->touchpath;

        if ( defined $link ) {
            $outer->child($link)->remove;
            symlink $outer->child('lib/.perlcrc'), $outer->child($link) or die "Unable to link $link: $!";
        }

        # -h: a link itself, which Perl's chown can't change
        system( 'chown', '-h', 1, map { $outer->child($_) } @$others ) == 0
            or die "Unable to change the owner of @$others";

        is( search( $outer->child('home/work/deep') ), [ undef, real( map { $outer->child($_) } @$expected ) ], $test_name );
    }
};

# lib/.perlcrc and home/work/deep/ in a new temp_dir
sub make_tree {
    my $outer = temp_dir('outer');

    $outer->child('lib/.perlcrc')->touchpath;
    $outer->child('home/work/deep')->mkdir;

    return $outer;
}

# Git root and lib dirs found from $dir, as realpath strings, so a tempdir under a
# symlink, as on macOS, compares equal
sub search {
    my $dir = shift;

    my ( $git_root, @lib_dirs ) = new_perlc(undef)->search_cwd($dir);

    my @found = map { defined $_ ? path($_)->realpath->stringify : undef } $git_root, @lib_dirs;

    return \@found;
}

# Each of @paths as a realpath string
sub real {
    my @paths = @_;

    my @real_paths = map { path($_)->realpath->stringify } @paths;

    return @real_paths;
}

# Why links to the root dir aren't links to another user's, as for root; undef if
# they are
sub skip_reason_for_owning_root_dir {
    my $own_file = temp_dir('own')->child('file')->touchpath;

    my $root_dir_owner = ( stat File::Spec->rootdir )[4];
    my $own_file_owner = ( stat "$own_file" )[4];

    my $skip_reason = $root_dir_owner == $own_file_owner ? 'the root directory has the same owner as a new file' : undef;

    return $skip_reason;
}

# Why files can't be given to another user, as only root can; undef if they can
sub skip_reason_for_changing_owner {
    my $file = temp_dir('chown')->child('file')->touchpath;

    my $is_changed  = $Config{osname} ne 'MSWin32' && chown( 1, -1, "$file" ) && ( stat "$file" )[4] == 1;
    my $skip_reason = $is_changed ? undef : 'only root can change the owner of a file';

    return $skip_reason;
}
