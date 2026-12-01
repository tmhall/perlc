#!/usr/bin/env perl

use strict;
use warnings;

use Test2::V0;

plan 2;

use Capture::Tiny qw(capture_stdout);
use FindBin qw($Bin);
use lib "$Bin/../lib", "$Bin/../../lib";

use Local::PerlcTest qw(
    make_lib_dir
    run_perlc
);

# Lib dir: App, using App::Model beneath it; .perlcrc saving their namespace,
# so perl -wc's line is all a clean run prints to STDERR
my $lib_dir = make_lib_dir(
    {   '.perlcrc'     => "namespaces:\n  - App\n",
        'App.pm'       => "package App;\nuse strict;\nuse warnings;\nuse App::Model;\n1;\n",
        'App/Model.pm' => "package App::Model;\nuse strict;\nuse warnings;\n1;\n",
    }
);

my @progress_bar_options = ( '--lib', $lib_dir, '--plugin', 'App::perlc::Plugin::ProgressBar' );

subtest 'STDERR not a terminal' => sub {
    plan 2;

    my $result = run_perlc(@progress_bar_options);

    is( $result->{exit}, 0, 'passes' ) or diag $result->{stderr};
    like( $result->{stderr}, qr/\A\S+ syntax OK\n\z/, 'draws no bar' );
};

subtest 'STDERR a terminal' => sub {
    skip_all 'IO::Pty is not installed' if !eval { require IO::Pty; 1 };

    plan 2;

    my $result = run_perlc_with_stderr_on_terminal(@progress_bar_options);

    is( $result->{exit}, 0, 'passes' ) or diag $result->{stderr};

    # A bar per package, counting what is loaded: App loads App::Model too.
    # Erased before perl -wc's line.
    my @expected_draws = (    #
        "\r\e[K[                    ] 0/2 App",
        "\r\e[K[####################] 2/2 App::Model",
        "\r\e[K",
    );

    my $expected_stderr = join '', @expected_draws;

    is( $result->{stderr} =~ s/perlc_\S+ [ ] syntax [ ] OK\n\z//xr,
        $expected_stderr, 'draws a bar of the packages loaded, then erases it' );
};

# As run_perlc, with STDERR a pseudo-terminal, in raw mode so output is as
# written
sub run_perlc_with_stderr_on_terminal {
    my @args = @_;

    my $pty = IO::Pty->new;
    $pty->slave->set_raw;

    open my $saved_stderr, '>&', \*STDERR    or die "Cannot save STDERR: $!";
    open STDERR,           '>&', $pty->slave or die "Cannot point STDERR at the terminal: $!";

    my ( $stdout, $status ) = capture_stdout { system $^X, "$Bin/../../bin/perlc", @args };

    open STDERR, '>&', $saved_stderr or die "Cannot restore STDERR: $!";
    close $saved_stderr or die "Cannot close the saved STDERR: $!";

    # Read before closing the slave, which may discard what is unread
    $pty->blocking(0);

    my $stderr = '';

    while ( sysread $pty, my $buffer, 4096 ) {
        $stderr .= $buffer;
    }

    $pty->close_slave;

    my %result = (
        exit   => $status >> 8,
        stdout => $stdout,
        stderr => $stderr,
    );

    return \%result;
}
