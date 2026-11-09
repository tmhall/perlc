#!/usr/bin/env perl

use strict;
use warnings;

use Capture::Tiny qw(capture);
use FindBin qw($Bin);
use Path::Tiny qw(path);

use Test2::V0;

# Checks that every module and script in the MANIFEST compiles, each in a perl
# of its own, so that a module missing a use of something it needs cannot pass
# because an earlier one loaded it.  It runs after the report of the
# environment, and before the other tests, whose failures would otherwise be
# the first sign of a module that does not compile.
#
# A warning is shown with diag, but fails only under AUTHOR_TESTING or
# RELEASE_TESTING, so that a deprecation in a newer perl does not stop the
# install of a working perlc.

my $root   = path($Bin)->parent->realpath;
my $lib    = $root->child('lib');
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

    for my $file (@modules) {
        my ($module) = $file =~ m{\Alib/(.+)\.pm\z};
        $module =~ s{/}{::}g;

        compiles( $module, '-e', "require $module" );
    }
};

subtest scripts => sub {
    plan 1 + @scripts;

    ok( scalar @scripts, 'the MANIFEST lists scripts' );

    for my $file (@scripts) {
        compiles( $file, '-c', $root->child($file)->stringify );
    }
};

# Runs the source lib's perl with the given arguments, and passes if it exits
# cleanly, with no warnings when strict.  Anything it prints to stderr, other
# than the syntax OK of perl -c, is shown either way.
sub compiles {
    my ( $name, @args ) = @_;

    my ( undef, $stderr, $exit ) = capture { system $^X, "-I$lib", @args };
    $stderr =~ s/^\S+ syntax OK\n//m;

    my $ok = ok( $exit == 0 && ( !$strict || $stderr eq '' ), "$name compiles" );
    diag $stderr if $stderr ne '';

    return $ok;
}
