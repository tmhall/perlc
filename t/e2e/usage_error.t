#!/usr/bin/env perl

use strict;
use warnings;

use Test2::V0;

plan 1;

use Carp qw(confess);
use FindBin qw($Bin);
use lib "$Bin/../lib", "$Bin/../../lib";

use Local::PerlcTest qw(make_lib_dir run_perlc temp_dir);

# A usage error prints its message, then the usage the --help it points to
# starts with, then the pointer

subtest 'a usage error ends with the usage of the --help it points to' => sub {
    my $lib_dir = make_lib_dir(    #
        {   'Foo.pm'   => "package Foo;\n1;\n",
            '.perlcrc' => "---\nnamespaces:\n  - Foo\n",
        }
    );
    my $bad_lib_dir = make_lib_dir( { '.perlcrc' => "--- []\n" } );
    my $missing_dir = temp_dir('missing')->child('lib');

    my @cases = (
        {   test_name             => 'an unknown option',
            argv                  => [ '--lib', $lib_dir, '--bogus' ],
            expected_message      => 'Unknown option: bogus',
            expected_help_command => 'perlc --help',
        },
        {   test_name             => 'a --lib that does not exist',
            argv                  => [ '--lib', $missing_dir ],
            expected_message      => "The --lib $missing_dir does not exist",
            expected_help_command => 'perlc --help',
        },
        {   test_name             => 'a badly formed .perlcrc',
            argv                  => [ '--lib', $bad_lib_dir ],
            expected_message      => "$bad_lib_dir/.perlcrc must be a yaml hash",
            expected_help_command => 'perlc --help',
        },
        {   test_name             => 'an invalid --script-id',
            argv                  => [ '--lib', $lib_dir, '--script-id', 'a b' ],
            expected_message      => '--script-id a b may only contain letters, numbers, underscores, dashes, and dots',
            expected_help_command => 'perlc --help',
        },
        {   test_name             => 'perlc config with a --lib that does not exist',
            argv                  => [ 'config', 'list', '--lib', $missing_dir ],
            expected_message      => "The --lib $missing_dir does not exist",
            expected_help_command => 'perlc config --help',
        },
    );

    plan 2 * @cases;

    for my $case (@cases) {
        my $test_name             = delete $case->{test_name}             // confess 'test_name is required';
        my $argv                  = delete $case->{argv}                  // confess 'argv is required';
        my $expected_message      = delete $case->{expected_message}      // confess 'expected_message is required';
        my $expected_help_command = delete $case->{expected_help_command} // confess 'expected_help_command is required';

        confess "Unrecognized keys: @{[ keys %$case ]}" if keys %$case;

        # Usage: the lines --help prints before its first blank line
        my ( undef, @help_words ) = split / /, $expected_help_command;
        my ($help_usage) = run_perlc( @help_words, '--lib', $lib_dir )->{stdout} =~ /\A(Usage:.*?\n)\n/s;

        my $result = run_perlc(@$argv);

        is( $result->{exit}, 2, "$test_name: exits 2" );
        is( $result->{stderr},
            "$expected_message\n\n$help_usage\nRun $expected_help_command for the options.\n",
            "$test_name: prints the message, the usage and the pointer"
          );
    }
};
