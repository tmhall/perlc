#!/usr/bin/env perl

use strict;
use warnings;

use Test2::V0;

plan 3;

use FindBin qw($Bin);
use lib "$Bin/../lib", "$Bin/../../lib";

use App::perlc::CLI;

use Local::NamedArgs;
use Local::PerlcTest qw(make_lib_dir run_perlc);

# Options declared config_add_only: a usage error anywhere but perlc config add

my %files = ( 'Foo.pm' => "package Foo;\n1;\n", '.perlcrc' => "default_cli:\n  lib_print: 1\n" );

my @options = grep { $_->is_config_add_only } App::perlc::CLI->meta->getopt_options;

my @commands = (
    {   test_name    => 'a compile check',
        args         => [],
        help_command => 'perlc --help',
    },
    {   test_name    => 'perlc config list',
        args         => [qw(config list)],
        help_command => 'perlc config --help',
    },
    {   test_name    => 'perlc config delete',
        args         => [qw(config delete --lib-print)],
        help_command => 'perlc config --help',
    },
);

subtest 'each alone' => sub {
    my @cases;

    for my $option (@options) {
        my $option_name = $option->option_name;

        # A flag turned off is given too
        push @cases, $option->is_flag ? ( ["--$option_name"], ["--no-$option_name"] ) : [ "--$option_name", 'x' ];
    }

    plan @commands * @cases;

    for my $command (@commands) {
        for my $option_args (@cases) {
            ( my $option_name = $option_args->[0] ) =~ s/\A--(?:no-)?//x;

            is_refused(
                %$command,
                option_args    => $option_args,
                expected_error => "--$option_name is only for perlc config add."
            );
        }
    }
};

subtest 'several' => sub {
    plan 1;

    is_refused(
        %{ $commands[0] },
        option_args    => [qw(--config-in-lib --description x)],
        expected_error => '--config-in-lib, --description are only for perlc config add.',
    );
};

subtest '--help still prints' => sub {
    plan 2;

    my $result = run_perlc( '--lib', make_lib_dir( \%files ), qw(--config-in-lib --help) );

    is( $result->{exit}, 0, 'exits 0' ) or diag $result->{stderr};
    like( $result->{stdout}, qr/\AUsage:/x, 'with the usage' );
};

# One assertion: perlc run with args then option_args exits 2, with the error, and
# leaves the .perlcrc as it was
sub is_refused {    ## no critic (RequireArgUnpacking) unpacked by Local::NamedArgs
    my $named_args = Local::NamedArgs->new(@_);

    my $test_name      = $named_args->get_r('test_name');
    my $args           = $named_args->get_r('args');
    my $help_command   = $named_args->get_r('help_command');
    my $option_args    = $named_args->get_r('option_args');
    my $expected_error = $named_args->get_r('expected_error');

    $named_args->done;

    my $lib_dir = make_lib_dir( \%files );
    my $result  = run_perlc( @$args, '--lib', $lib_dir, @$option_args );

    my $got = {
        exit    => $result->{exit},
        stderr  => $result->{stderr},
        perlcrc => $lib_dir->child('.perlcrc')->slurp_utf8,
    };
    my $expected = {
        exit    => 2,
        stderr  => "$expected_error\n\nRun $help_command for usage.\n",
        perlcrc => $files{'.perlcrc'},
    };

    is( $got, $expected, "$test_name: @$option_args" );

    return;
}
