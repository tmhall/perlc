#!/usr/bin/env perl

use strict;
use warnings;

## no critic (RequireExtendedFormatting) the patterns match literal messages

use Test2::V0;

plan 3;

use FindBin qw($Bin);
use lib "$Bin/../lib", "$Bin/../../lib";

use Local::NamedArgs;
use Local::PerlcTest qw(
    make_lib_dir
    run_perlc
);

# Options given an empty value, as from --ignore "$PKG" with PKG unset

my %files = ( 'Foo.pm' => "package Foo;\nuse strict;\nuse warnings;\n1;\n" );

subtest 'a check' => sub {
    my @cases = (
        { option => '--env-override-json',  expected_stderr => qr/^--env-override-json  must be a json hash$/m },
        { option => '--fake-missing-cpan',  expected_stderr => qr/^--fake-missing-cpan  is not a package name$/m },
        { option => '--ignore',             expected_stderr => qr/^Use of uninitialized value/m },
        { option => '--isolated-namespace', expected_stderr => qr/^--isolated-namespace  does not match anything/m },
        { option => '--plugin',             expected_stderr => qr/^Use of uninitialized value/m },
        { option => '--script-id',          expected_stderr => qr/^--script-id  may only contain letters/m },
        { option => '--setup-do',           expected_stderr => qr/^--setup-do  is not a readable file$/m },
        { option => '--setup-eval-cmd',     expected_stderr => qr/^--setup-eval-cmd cmd is required at /m },
    );

    plan 2 * @cases;

    my $lib_dir = make_lib_dir( \%files );

    for my $case (@cases) {
        my $named_args      = Local::NamedArgs->new(%$case);
        my $option          = $named_args->get_r('option');
        my $expected_stderr = $named_args->get_r('expected_stderr');

        $named_args->done;

        my $result = run_perlc( '--lib', $lib_dir, $option, '' );

        isnt( $result->{exit}, 0, "$option: fails" );
        like( $result->{stderr}, $expected_stderr, "$option: says why" );
    }
};

subtest 'perlc config add' => sub {
    my @cases = (
        {   test_name => '--setup-do',
            args      => [ '--setup-do', '' ],
        },
        {   test_name => '--setup-eval-cmd',
            args      => [ '--setup-eval-cmd', '' ],
        },
        {   test_name => '--description',
            args      => [ 'soap', '--description', '' ],
        },
    );

    plan 2 * @cases;

    for my $case (@cases) {
        my $named_args = Local::NamedArgs->new(%$case);
        my $test_name  = $named_args->get_r('test_name');
        my $args       = $named_args->get_r('args');

        $named_args->done;

        my $lib_dir = make_lib_dir( \%files );
        my $result  = run_perlc( qw(config add), @$args, '--lib', $lib_dir );

        is( $result->{exit}, 0, "$test_name: is no error" );
        isnt( $lib_dir->child('.perlcrc')->slurp_utf8, '', "$test_name: is saved" );
    }
};

subtest 'a custom option' => sub {
    plan 4;

    my $lib_dir = make_lib_dir( \%files );

    run_perlc( qw(config add skip=NAME --description x --ignore NAME --lib), $lib_dir );
    run_perlc( qw(config add db=NAME --description x --env-override-json), '{"DB":"NAME"}', '--lib', $lib_dir );

    my $result = run_perlc( '--lib', $lib_dir, '--skip', '' );
    is( $result->{exit}, 2, 'an empty value that is all of an option it fills in' );
    like( $result->{stderr}, qr/^Use of uninitialized value/m, 'warns' );

    $result = run_perlc( '--lib', $lib_dir, '--db', '' );
    is( $result->{exit}, 0, 'an empty value that is part of one' ) or diag $result->{stderr};
    unlike( $result->{stderr}, qr/empty/, 'is no error' );
};
