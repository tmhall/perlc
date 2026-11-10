#!/usr/bin/env perl

use strict;
use warnings;

use FindBin qw($Bin);
use Path::Tiny qw(path);
use Pod::Checker ();

use Test2::V0;

# Checks the POD of every module and script in the MANIFEST with Pod::Checker,
# which is core.  --help, --man and every usage error are rendered from the POD
# of bin/perlc by Pod::Usage, so a mistake in it reaches the user.  A file
# without any POD passes.
#
# An error fails.  A warning is shown with diag, but fails only under
# AUTHOR_TESTING or RELEASE_TESTING, as in t/01-compile.t, so that a stricter
# Pod::Checker does not stop the install of a working perlc.

my $root   = path($Bin)->parent->realpath;
my $strict = $ENV{AUTHOR_TESTING} || $ENV{RELEASE_TESTING};

my @manifest = map { m{\A(\S+)} ? $1 : () } $root->child('MANIFEST')->lines_utf8( { chomp => 1 } );

my @modules = grep {m{\Alib/.+\.pm\z}} @manifest;
my @scripts = grep {m{\Abin/}} @manifest;

plan 2;

# Each subtest first checks that the MANIFEST lists any, as none would mean the
# parse of it has gone wrong, and would otherwise pass with nothing checked

subtest modules => sub {
    plan 1 + @modules;

    ok( scalar @modules, 'the MANIFEST lists modules' );

    pod_ok($_) for @modules;
};

subtest scripts => sub {
    plan 1 + @scripts;

    ok( scalar @scripts, 'the MANIFEST lists scripts' );

    pod_ok($_) for @scripts;
};

# Passes if the POD of the file has no errors, and no warnings when strict.
# What Pod::Checker reports is shown either way.
sub pod_ok {
    my ($file) = @_;

    my $report  = '';
    my $checker = Pod::Checker->new( -warnings => 2 );

    open my $report_fh, '>', \$report or die "Cannot open a string: $!";
    $checker->parse_from_file( $root->child($file)->stringify, $report_fh );
    close $report_fh or die "Cannot close a string: $!";

    # num_errors is -1 when there is no POD at all
    my $ok = ok( $checker->num_errors <= 0 && ( !$strict || $checker->num_warnings == 0 ), "$file has valid POD" );
    diag $report if $report ne '';

    return $ok;
}
