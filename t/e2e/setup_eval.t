#!/usr/bin/env perl

use strict;
use warnings;

## no critic (RequireExtendedFormatting) the patterns match literal messages

use Test2::V0;

plan 2;

use Carp qw(confess);
use FindBin qw($Bin);
use lib "$Bin/../lib", "$Bin/../../lib";

use Path::Tiny qw(path);

use Local::PerlcTest qw(
    make_lib_dir
    run_perlc
);

subtest '--setup-eval-cmd evals the printed code before any package is used' => sub {
    my @cases = (
        {   test_name => 'code setting %ENV',
            cmds      => [q{echo '$ENV{PERLC_TEST_ENV} = "on";'}],
        },
        {   test_name => 'code without strict, in package main, as a file run with do',
            cmds      => [q{echo '$Value = "on"; $ENV{PERLC_TEST_ENV} = $main::Value;'}],
        },
        {   test_name => 'each command in order',
            cmds      => [ q{echo '$Value = "on";'}, q{echo '$ENV{PERLC_TEST_ENV} = $Value;'} ],
        },
        {   test_name      => 'a failing command',
            cmds           => [q{echo '$ENV{PERLC_TEST_ENV} = "on";'; exit 3}],
            expected_error => q{--setup-eval-cmd echo '$ENV{PERLC_TEST_ENV} = "on";'; exit 3 exited with status 3},
        },
        {   test_name      => 'code that dies',
            cmds           => [q{echo 'die "no setup"'}],
            expected_error =>
                q{--setup-eval-cmd echo 'die "no setup"' printed code that failed: no setup at setup-eval-cmd output line 1.},
        },
    );

    plan 2 * @cases;

    my $lib_dir = make_lib_dir(
        {   'NeedsEnv.pm' => <<'END_OF_PM',
package NeedsEnv;
use strict;
use warnings;
BEGIN { die "PERLC_TEST_ENV is not set\n" if ( $ENV{PERLC_TEST_ENV} // '' ) ne 'on' }
1;
END_OF_PM
        }
    );

    local $ENV{PERLC_TEST_ENV} = undef;

    for my $case (@cases) {
        my $test_name      = delete $case->{test_name} // confess 'test_name is required';
        my $cmds           = delete $case->{cmds}      // confess 'cmds is required';
        my $expected_error = delete $case->{expected_error};

        confess "Unrecognized keys: @{[ keys %$case ]}" if keys %$case;

        my $result = run_perlc( '--lib', $lib_dir, map { ( '--setup-eval-cmd', $_ ) } @$cmds );

        if ( defined $expected_error ) {
            isnt( $result->{exit}, 0, "$test_name: fails" );
            like( $result->{stderr}, qr/^\Q$expected_error\E$/m, "$test_name: says why" );
        } else {
            is( $result->{exit}, 0, "$test_name: passes" ) or diag $result->{stderr};
            like( $result->{stderr}, qr/syntax OK/, "$test_name: perl -c reports syntax OK" );
        }
    }
};

subtest '--setup-eval-cmd output stays out of the generated script' => sub {
    plan 3;

    my $lib_dir = make_lib_dir(
        {   'NeedsEnv.pm' => <<'END_OF_PM',
package NeedsEnv;
use strict;
use warnings;
BEGIN { die "PERLC_TEST_ENV is not set\n" if ( $ENV{PERLC_TEST_ENV} // '' ) ne 'xxxy' }
1;
END_OF_PM
        }
    );

    # Prints a value its own text doesn't hold
    my @cmd_option = ( '--setup-eval-cmd', q{perl -e 'print q($ENV{PERLC_TEST_ENV} = "), "x" x 3, q(y";)'} );

    local $ENV{PERLC_TEST_ENV} = undef;

    my $result = run_perlc( '--lib', $lib_dir, @cmd_option );
    is( $result->{exit}, 0, 'applies the output' ) or diag $result->{stderr};

    $result = run_perlc( '--lib', $lib_dir, @cmd_option, '--script-only', '--script-id', "e2e_setup_eval_$$" );
    is( $result->{exit}, 0, 'builds the script' ) or diag $result->{stderr};

    chomp( my $script_path = $result->{stdout} );
    my $script = path($script_path);

    unlike( $script->slurp_utf8, qr/xxxy/, 'without the output' );

    $script->remove;
};
