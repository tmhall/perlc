#!/usr/bin/env perl

use strict;
use warnings;

## no critic (RequireExtendedFormatting) the patterns match literal messages

use Test2::V0;

plan 1;

use FindBin qw($Bin);
use lib "$Bin/../lib", "$Bin/../../lib";

use Capture::Tiny qw(capture);
use Path::Tiny qw(path);

use PerlcTest qw(temp_dir);

my $ROOT = path($Bin)->parent(2)->realpath;

# The CPAN distribution leaves out lib/.perlcrc, but installing from a checkout
# does not, so Makefile.PL is run on a copy of the files it needs, along with a
# lib/.perlcrc
subtest 'lib/.perlcrc is not installed' => sub {
    my @cases = ( 'lib/.perlcrc', 'lib/App/.perlcrc' );

    plan 2 + @cases;

    my $dist = temp_dir('dist');

    for my $file ( 'Makefile.PL', 'bin/perlc', 'lib/App/perlc.pm' ) {
        $ROOT->child($file)->copy( $dist->child($file)->touchpath );
    }

    $dist->child($_)->touchpath->spew_utf8("# perlc\n") for @cases;

    my ( $stdout, $stderr, $exit ) = capture {
        my $cwd = Path::Tiny->cwd;
        chdir $dist or die "chdir $dist: $!";
        system $^X, 'Makefile.PL';
        chdir $cwd or die "chdir $cwd: $!";
        $? >> 8;
    };

    is( $exit, 0, 'perl Makefile.PL succeeds' ) or diag $stdout, $stderr;

    my $makefile = $dist->child('Makefile')->slurp_utf8;

    like( $makefile, qr{\Qblib/lib/App/perlc.pm\E}, q{the modules are still installed} );

    for my $case (@cases) {
        unlike( $makefile, qr{\Q$case\E}, "$case is not installed" );
    }
};
