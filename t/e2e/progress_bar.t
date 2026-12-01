#!/usr/bin/env perl

use strict;
use warnings;

use Test2::V0;

plan 3;

use Capture::Tiny qw(capture_stdout);
use Carp qw(confess);
use FindBin qw($Bin);
use IO::Select;
use POSIX qw(
    WNOHANG
    _exit
);
use lib "$Bin/../lib", "$Bin/../../lib";

use Local::PerlcTest qw(
    make_lib_dir
    run_perlc
);

# Each lib dir has a .perlcrc saving its namespace, App, so perl -wc's line is
# all a clean run prints to STDERR
my $SAVES_APP = "namespaces:\n  - App\n";

subtest 'STDERR not a terminal' => sub {
    plan 2;

    my $lib_dir = make_lib_dir(
        {   '.perlcrc' => $SAVES_APP,
            'App.pm'   => "package App;\nuse strict;\nuse warnings;\n1;\n",
        }
    );

    my $result = run_perlc( '--lib', $lib_dir, '--plugin', 'App::perlc::Plugin::ProgressBar' );

    is( $result->{exit}, 0, 'passes' ) or diag $result->{stderr};
    like( $result->{stderr}, qr/\A\S+ syntax OK\n\z/, 'draws no bar' );
};

subtest 'STDERR a terminal' => sub {
    skip_all 'IO::Pty is not installed' if !eval { require IO::Pty; 1 };

    # Packages are used in name order.  Erased before perl -wc's line.
    my @cases = (
        {   test_name => 'each package loading only itself',
            files     => {
                'App.pm'       => "package App;\n1;\n",
                'App/Model.pm' => "package App::Model;\n1;\n",
            },
            expected_draws => [    #
                "\r\e[K[                    ] 0/2 App",
                "\r\e[K[##########          ] 1/2 App::Model",
                "\r\e[K",
            ],
        },
        {   test_name => 'an already-loaded package is not drawn',
            files     => {
                'App.pm'       => "package App;\nuse App::Model;\nuse App::View;\n1;\n",
                'App/Model.pm' => "package App::Model;\n1;\n",
                'App/View.pm'  => "package App::View;\n1;\n",
                'App/Zed.pm'   => "package App::Zed;\n1;\n",
            },
            expected_draws => [    #
                "\r\e[K[                    ] 0/4 App",
                "\r\e[K[###############     ] 3/4 App::Zed",
                "\r\e[K",
            ],
        },
    );

    plan 2 * @cases;

    for my $case (@cases) {
        my $test_name      = delete $case->{test_name}      // confess 'test_name is required';
        my $files          = delete $case->{files}          // confess 'files is required';
        my $expected_draws = delete $case->{expected_draws} // confess 'expected_draws is required';

        confess "Unrecognized keys: @{[ keys %$case ]}" if keys %$case;

        my $lib_dir = make_lib_dir( { '.perlcrc' => $SAVES_APP, %$files } );

        my $result = run_perlc_with_stderr_on_terminal( '--lib', $lib_dir, '--plugin', 'App::perlc::Plugin::ProgressBar' );

        is( $result->{exit},                      0,                            "$test_name: passes" ) or diag $result->{stderr};
        is( strip_syntax_ok( $result->{stderr} ), join( '', @$expected_draws ), "$test_name: draws the packages loaded" );
    }
};

subtest 'STDERR a terminal, a long run' => sub {
    skip_all 'IO::Pty is not installed' if !eval { require IO::Pty; 1 };

    plan 3;

    # 100 packages loading nothing else, so each use grows %INC
    my $package_count = 100;

    my %files = map { sprintf( 'App/P%03d.pm', $_ ) => sprintf( "package App::P%03d;\n1;\n", $_ ) } 1 .. $package_count;

    my $lib_dir = make_lib_dir( { '.perlcrc' => $SAVES_APP, %files } );

    my $result = run_perlc_with_stderr_on_terminal( '--lib', $lib_dir, '--plugin', 'App::perlc::Plugin::ProgressBar' );

    is( $result->{exit}, 0, 'passes' ) or diag $result->{stderr};

    my $draw_count = () = $result->{stderr} =~ /\e\[K\[/g;

    ok( $draw_count < $package_count, 'redraws less often than once per package' ) or diag "Drew $draw_count bars";
    like( strip_syntax_ok( $result->{stderr} ), qr/\r\e\[K\z/, 'erases the bar at the end' );
};

# STDERR without perl -wc's line, named for the generated script
sub strip_syntax_ok {
    my ($stderr) = @_;

    my $stderr_before_syntax_ok = $stderr =~ s/perlc_\S+ [ ] syntax [ ] OK\n\z//xr;

    return $stderr_before_syntax_ok;
}

# As run_perlc, with STDERR a pseudo-terminal, in raw mode so output is as
# written.  Read while perlc runs: a full terminal buffer would block it.
sub run_perlc_with_stderr_on_terminal {
    my @args = @_;

    my $pty = IO::Pty->new;
    $pty->slave->set_raw;
    $pty->blocking(0);

    my $stderr = '';
    my $status;

    my $stdout = capture_stdout {
        my $pid = fork // die "Cannot fork: $!";

        if ( $pid == 0 ) {
            open STDERR, '>&', $pty->slave or _exit(126);
            exec $^X, "$Bin/../../bin/perlc", @args or _exit(127);
        }

        my $pty_select = IO::Select->new($pty);

        # Reaped before the last read, so that read takes all perlc wrote
        while ( !defined $status ) {
            if ( waitpid( $pid, WNOHANG ) == $pid ) {
                $status = $?;
            }

            $pty_select->can_read(0.05);

            while ( sysread $pty, my $buffer, 4096 ) {
                $stderr .= $buffer;
            }
        }
    };

    $pty->close_slave;

    my %result = (
        exit   => $status >> 8,
        stdout => $stdout,
        stderr => $stderr,
    );

    return \%result;
}
