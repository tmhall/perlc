#!/usr/bin/env perl

use strict;
use warnings;

use Test2::V0;

use Capture::Tiny qw(capture);
use FindBin qw($Bin);
use lib "$Bin/../lib";

use Path::Tiny qw(path);

use PerlcTest qw(temp_dir);

# A .perlcrc in this machine's @INC, as one installed into site_perl by mistake,
# changes nothing the tests see: perlc, run by them, doesn't find it.  Each test
# file comparing perlc's warnings about @INC, run with a stray one in @INC.

my $ROOT = path($Bin)->parent(2);

my @test_files = map { $ROOT->child($_) } qw(
    t/component/inc.t
    t/e2e/repository.t
    t/e2e/repository_errors.t
);

plan scalar @test_files;

my $stray_dir = temp_dir('stray');
$stray_dir->child('.perlcrc')->spew_utf8("namespaces:\n  - Stray\n");
$stray_dir->child('Other.pm')->spew_utf8("package Other;\n1;\n");

for my $test_file (@test_files) {
    my ( $stdout, $stderr, $exit ) = capture {
        local $ENV{PERL5OPT} = "-I$stray_dir";    # In @INC as the machine's own dirs are
        system $^X, '-I' . $ROOT->child('lib'), $test_file;
    };

    is( $exit, 0, "@{[ $test_file->relative($ROOT) ]} passes with a stray .perlcrc in \@INC" )
        or diag "$stdout$stderr";
}
