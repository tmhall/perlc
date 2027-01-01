#!/usr/bin/env perl

use strict;
use warnings;

use Test2::V0;

plan 5;

use Config qw(%Config);
use FindBin qw($Bin);
use lib "$Bin/../lib", "$Bin/../../lib";

use App::perlc::LibPathFinder qw(
    find_perlcrc
    get_inc_perlcrcs
    search_cwd
);
use App::perlc::Path;
use App::perlc::UsageError;

use Local::NamedArgs;
use Local::PerlcTest qw(
    skip_reason_for_making_symlinks
    temp_dir
);

# Finding a lib dir whose .perlcrc is in its parent, naming it.  Each case: files in a
# new dir, none of it in git.  In expected errors, ROOT is that dir.

my $TWO_FOR_LIB = "More than one .perlcrc for the lib directory ROOT/lib:\n"    #
    . "    ROOT/.perlcrc\n"                                                     #
    . "    ROOT/lib/.perlcrc\n"                                                 #
    . 'Delete one of them';

my $LIB_IS_GONE = "ROOT/.perlcrc is for the lib directory lib, which is gone.\n"
    . 'If it was renamed, run perlc config add --lib <its new name>';

my $NAMES_LIB = "lib_dir: lib\nnamespaces:\n  - Foo\n";

# As when loading a .perlcrc in inc.t: older Perls load parts of themselves from @INC on
# first use, which the @INC cases replace
{
    my $dir = make_dir( { '.perlcrc' => $NAMES_LIB, 'lib/Foo.pm' => '' } );
    search_cwd($dir);
}

subtest 'from the cwd' => sub {
    my @cases = (
        {   test_name => 'from the parent',
            files     => { '.perlcrc' => $NAMES_LIB, 'lib/Foo.pm' => '' },
            from      => '.',
            expected  => ['lib'],
        },
        {   test_name => 'from the lib directory',
            files     => { '.perlcrc' => $NAMES_LIB, 'lib/Foo.pm' => '' },
            from      => 'lib',
            expected  => ['lib'],
        },
        {   test_name => 'from a directory beside the lib directory',
            files     => { '.perlcrc' => $NAMES_LIB, 'lib/Foo.pm' => '', 't/foo.t' => '' },
            from      => 't',
            expected  => ['lib'],
        },
        {   test_name => 'a lib directory of any name',
            files     => { '.perlcrc' => "lib_dir: site_perl\n", 'site_perl/Foo.pm' => '' },
            from      => '.',
            expected  => ['site_perl'],
        },
        {   test_name => 'one that names its own directory, as one that names none',
            files     => { 'lib/.perlcrc' => "lib_dir: .\n" },
            from      => '.',
            expected  => ['lib'],
        },

        # As from a directory of checkouts
        {   test_name => 'one in a child, for a grandchild, is passed over',
            files     => {
                '.perlcrc'            => "lib_dir: outer_lib\n",
                'outer_lib/Foo.pm'    => '',
                'src/repo/.perlcrc'   => $NAMES_LIB,
                'src/repo/lib/Foo.pm' => ''
            },
            from     => 'src',
            expected => ['outer_lib'],
        },

        # Two lib dirs side by side, as one parent can name only one
        {   test_name => 'beside another lib directory with its own: from the parent, the one it names',
            files     => { '.perlcrc' => $NAMES_LIB, 'lib/Foo.pm' => '', 'lib2/.perlcrc' => '' },
            from      => '.',
            expected  => ['lib'],
        },
        {   test_name => 'beside another lib directory with its own: from that one, that one',
            files     => { '.perlcrc' => $NAMES_LIB, 'lib/Foo.pm' => '', 'lib2/.perlcrc' => '' },
            from      => 'lib2',
            expected  => ['lib2'],
        },

        {   test_name      => 'two for one lib directory, from the parent',
            files          => { '.perlcrc' => $NAMES_LIB, 'lib/.perlcrc' => '' },
            from           => '.',
            expected_error => $TWO_FOR_LIB,
        },
        {   test_name      => 'two for one lib directory, from the lib directory',
            files          => { '.perlcrc' => $NAMES_LIB, 'lib/.perlcrc' => '' },
            from           => 'lib',
            expected_error => $TWO_FOR_LIB,
        },
        {   test_name      => 'two, the one in the lib directory for a child of it, from that child',
            files          => { '.perlcrc' => $NAMES_LIB, 'lib/.perlcrc' => "lib_dir: deeper\n", 'lib/deeper/Foo.pm' => '' },
            from           => 'lib/deeper',
            expected_error => $TWO_FOR_LIB,
        },
        {   test_name      => 'the lib directory is gone',
            files          => { '.perlcrc' => $NAMES_LIB, 'lib2/Foo.pm' => '' },
            from           => 'lib2',
            expected_error => $LIB_IS_GONE,
        },
    );

    plan scalar @cases;

    for my $case (@cases) {
        my $args           = Local::NamedArgs->new(%$case);
        my $test_name      = $args->get_r('test_name');
        my $files          = $args->get_r('files');
        my $from           = $args->get_r('from');
        my $expected       = $args->get_o('expected');
        my $expected_error = $args->get_o('expected_error');

        $args->done;

        my $dir = make_dir($files);

        if ( defined $expected_error ) {
            is( usage_error( $dir, sub { search_cwd( $dir->child($from) ) } ), $expected_error, $test_name );
        } else {
            my ( undef, @perlcrcs ) = search_cwd( $dir->child($from) );

            is( [ map { $_->lib_path->stringify } @perlcrcs ], [ map { $dir->child($_)->stringify } @$expected ], $test_name );
        }
    }
};

subtest '--lib' => sub {
    my @cases = (
        {   test_name      => 'one in the parent that names it',
            files          => { '.perlcrc' => "${NAMES_LIB}default_cli:\n  lib_print: 1\n", 'lib/Foo.pm' => '' },
            lib_dir        => 'lib',
            expected_saved => 1,
        },
        {   test_name => 'one in the parent that names another',
            files     => { '.perlcrc' => "${NAMES_LIB}default_cli:\n  lib_print: 1\n", 'lib/Foo.pm' => '', 'lib2/Foo.pm' => '' },
            lib_dir   => 'lib2',
            expected_saved => 0,
        },
        {   test_name      => 'one in it that names a child of it',
            files          => { '.perlcrc' => "${NAMES_LIB}default_cli:\n  lib_print: 1\n", 'lib/Foo.pm' => '' },
            lib_dir        => '.',
            expected_saved => 0,
        },
        {   test_name      => 'two for it',
            files          => { '.perlcrc' => $NAMES_LIB, 'lib/.perlcrc' => '' },
            lib_dir        => 'lib',
            expected_error => $TWO_FOR_LIB,
        },
        {   test_name      => 'one in the parent that names one that is gone, maybe renamed to it',
            files          => { '.perlcrc' => $NAMES_LIB, 'lib2/Foo.pm' => '' },
            lib_dir        => 'lib2',
            expected_error => $LIB_IS_GONE,
        },
    );

    plan scalar @cases;

    for my $case (@cases) {
        my $args           = Local::NamedArgs->new(%$case);
        my $test_name      = $args->get_r('test_name');
        my $files          = $args->get_r('files');
        my $lib_dir        = $args->get_r('lib_dir');
        my $expected_saved = $args->get_o('expected_saved');
        my $expected_error = $args->get_o('expected_error');

        $args->done;

        my $dir = make_dir($files);

        if ( defined $expected_error ) {
            is( usage_error( $dir, sub { find_perlcrc( lib_dir => $dir->child($lib_dir) ) } ), $expected_error, $test_name );
        } else {
            my $perlcrc = find_perlcrc( lib_dir => $dir->child($lib_dir) );
            my $found   = { lib_path => $perlcrc->lib_path->stringify, default_cli => $perlcrc->default_cli->TO_HASH };

            is( $found,
                {   lib_path    => $dir->child($lib_dir)->stringify,
                    default_cli => $expected_saved ? { lib_print => 1 } : {},
                },
                $test_name . ( $expected_saved ? ': used' : ': not used' )
              );
        }
    }
};

# One another user owns may run commands.  Only root can make such a file, but anyone can
# link to one: the root dir's owner is another user
subtest q{another user's .perlcrc in the parent} => sub {
    if ( my $skip_reason = skip_reason_for_making_symlinks() || skip_reason_for_owning_root_file() ) {
        skip_all $skip_reason;
    }

    plan 2;

    # Readable, and root's: an empty file, so for its own dir, not lib
    my $dir = make_dir( { 'lib/Foo.pm' => '' } );
    symlink '/dev/null', $dir->child('.perlcrc') or die "Unable to link: $!";

    is( usage_error( $dir, sub { search_cwd( $dir->child('lib') ) } ),
        "Not using a lib directory when it or its .perlcrc has a different owner than the cwd:\n"
            . "    ROOT\n"
            . 'Choose the lib directory with --lib',
        'from the cwd: an error'
      );
    is( find_perlcrc( lib_dir => $dir->child('lib') )->is_saved ? 1 : 0, 0, '--lib: not used when not for it' );
};

# As in a shared /tmp: naming the lib dir doesn't vouch for a file above it
subtest q{another user's .perlcrc in the parent, naming the lib directory, as root} => sub {
    my $dir     = make_dir( { '.perlcrc' => $NAMES_LIB, 'lib/Foo.pm' => '' } );
    my $perlcrc = $dir->child('.perlcrc');

    if ( $Config{osname} eq 'MSWin32' || !chown( 1, -1, "$perlcrc" ) || ( stat "$perlcrc" )[4] != 1 ) {
        skip_all 'only root can change the owner of a file';
    }

    plan 3;

    my $lib_dir = $dir->child('lib');

    is( usage_error( $dir, sub { find_perlcrc( lib_dir => $lib_dir ) } ),
        'ROOT/.perlcrc has a different owner than its lib directory, --lib ROOT/lib',
        '--lib: an error'
      );

    my @perlcrcs;
    my $warnings = warnings {
        local @INC = ("$lib_dir");
        @perlcrcs = get_inc_perlcrcs();
    };

    is( \@perlcrcs, [], '@INC: not used' );
    is( [ map { with_root( $dir, $_ ) } @$warnings ],
        ["Ignoring ROOT/.perlcrc in \@INC, as its owner is not the owner of ROOT/lib.\n\n"],
        '@INC: says why'
      );
};

subtest '@INC' => sub {
    my @cases = (
        {   test_name        => 'one in the parent that names it',
            files            => { '.perlcrc' => $NAMES_LIB, 'lib/Foo.pm' => '' },
            inc              => ['lib'],
            expected         => ['lib'],
            expected_warning => undef,
        },
        {   test_name        => 'one in the parent that names another',
            files            => { '.perlcrc' => $NAMES_LIB, 'lib/Foo.pm' => '', 'lib2/Foo.pm' => '' },
            inc              => ['lib2'],
            expected         => [],
            expected_warning => undef,
        },
        {   test_name        => 'one in it that names a child of it',
            files            => { '.perlcrc' => $NAMES_LIB, 'lib/Foo.pm' => '' },
            inc              => ['.'],
            expected         => [],
            expected_warning => undef,
        },
        {   test_name        => 'one in the parent saving other namespaces',
            files            => { '.perlcrc' => $NAMES_LIB, 'lib/Foo.pm' => '', 'lib/Bar.pm' => '' },
            inc              => ['lib'],
            expected         => [],
            expected_warning => "Ignoring ROOT/.perlcrc in \@INC, as it is for Foo, but the directory also holds Bar.\n"
                . "If it was installed by mistake with other modules, delete it.\n"
                . "If perlc should check ROOT/lib, run perlc config add --lib ROOT/lib to update it.\n\n",
        },
        {   test_name        => 'two for it',
            files            => { '.perlcrc' => $NAMES_LIB, 'lib/.perlcrc' => '' },
            inc              => ['lib'],
            expected         => [],
            expected_warning => "Ignoring the .perlcrc for ROOT/lib in \@INC:\n$TWO_FOR_LIB\n\n",
        },
        {   test_name        => 'one above two directories, for one that is gone: one warning',
            files            => { '.perlcrc' => $NAMES_LIB, 'lib2/Foo.pm' => '', 'lib3/Foo.pm' => '' },
            inc              => [ 'lib2', 'lib3' ],
            expected         => [],
            expected_warning => "Ignoring the .perlcrc for ROOT/lib2 in \@INC:\n$LIB_IS_GONE\n\n",
        },
    );

    plan 2 * @cases;

    for my $case (@cases) {
        my $args             = Local::NamedArgs->new(%$case);
        my $test_name        = $args->get_r('test_name');
        my $files            = $args->get_r('files');
        my $inc              = $args->get_r('inc');
        my $expected         = $args->get_r('expected');
        my $expected_warning = $args->get_o('expected_warning');

        $args->done;

        my $dir = make_dir($files);

        my @perlcrcs;
        my $warnings = warnings {
            local @INC = map { $dir->child($_)->stringify } @$inc;
            @perlcrcs = get_inc_perlcrcs();
        };

        is( [ map { $_->lib_path->stringify } @perlcrcs ],
            [ map { $dir->child($_)->stringify } @$expected ],
            "$test_name: found"
          );
        is( [ map { with_root( $dir, $_ ) } @$warnings ],
            [ defined $expected_warning ? $expected_warning : () ],
            "$test_name: warnings"
          );
    }
};

# New dir holding $files, each path mapped to its content
sub make_dir {
    my $files = shift;

    my $dir = temp_dir('in_parent')->realpath;

    for my $file ( sort keys %$files ) {
        $dir->child($file)->touchpath->spew_utf8( $files->{$file} );
    }

    return $dir;
}

# The usage error $code throws, with $dir as ROOT
sub usage_error {
    my ( $dir, $code ) = @_;

    my $error       = dies { $code->() };
    my $usage_error = App::perlc::UsageError->caught($error) or die $error || 'No error';
    my $message     = with_root( $dir, $usage_error->message );

    return $message;
}

# $text with $dir as ROOT
sub with_root {
    my ( $dir, $text ) = @_;

    $text =~ s/\Q$dir\E/ROOT/g;

    return $text;
}

# Why a link to /dev/null isn't one to another user's file, as for root; undef if it is
sub skip_reason_for_owning_root_file {
    my $own_file = temp_dir('own')->child('file')->touchpath;

    my $null_owner     = ( stat '/dev/null' )[4];
    my $own_file_owner = ( stat "$own_file" )[4];

    my $skip_reason = !defined $null_owner || $null_owner == $own_file_owner ? 'no file of another user to link to' : undef;

    return $skip_reason;
}
