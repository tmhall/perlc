#!/usr/bin/env perl

use strict;
use warnings;

use FindBin qw($Bin);
use Path::Tiny qw(path);
use Pod::Checker ();

use Test2::V0;

# POD of every MANIFEST module and script, by Pod::Checker (core).  Pod::Usage
# renders --help, --man and usage errors from bin/perlc's POD, so its mistakes
# reach users.  A file without POD passes.
#
# Errors fail.  Warnings shown with diag, failing only under AUTHOR_TESTING or
# RELEASE_TESTING, as in t/01-compile.t, so a stricter Pod::Checker doesn't stop
# installing a working perlc.

my $root   = path($Bin)->parent->realpath;
my $strict = $ENV{AUTHOR_TESTING} || $ENV{RELEASE_TESTING};

my @manifest = map { m{\A(\S+)} ? $1 : () } $root->child('MANIFEST')->lines_utf8( { chomp => 1 } );

my @modules = grep {m{\Alib/.+\.pm\z}} @manifest;
my @scripts = grep {m{\Abin/}} @manifest;

plan 2;

# Each subtest first checks the MANIFEST lists any: none means its parse went
# wrong, else passes checking nothing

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

# Passes if the file's POD has no errors, and no warnings when strict.
# Pod::Checker's report shown either way.
sub pod_ok {
    my ($file) = @_;

    my $report  = '';
    my $checker = Pod::Checker->new( -warnings => 2 );

    open my $report_fh, '>', \$report or die "Cannot open a string: $!";
    $checker->parse_from_file( $root->child($file)->stringify, $report_fh );
    close $report_fh or die "Cannot close a string: $!";

    # num_errors is -1 when no POD at all
    my $ok = ok( $checker->num_errors <= 0 && ( !$strict || $checker->num_warnings == 0 ), "$file has valid POD" );
    diag $report if $report ne '';

    return $ok;
}
