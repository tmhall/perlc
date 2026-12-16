package Test::perlc;

use strict;
use warnings;

BEGIN {
    ## no critic (ProhibitAutomaticExportation) assertions, exported as Test::More's are
    our @EXPORT = qw(
        perlc_no_warnings_ok
        perlc_ok
    );
    ## use critic
}

use Exporter qw(import);    # first: guards against a future circular use
use Carp qw(confess);
use File::Basename qw(dirname);
use File::Spec;
use File::Temp;
use IPC::Open3 qw(open3);
use Test::Builder;

my $TEST_BUILDER = Test::Builder->new;

# Dir this module loaded from, given to the perlc run so it loads the App::perlc
# installed beside it, whatever PERL5LIB says
my $INSTALLED_LIB_DIR = File::Spec->rel2abs( dirname( dirname( $INC{'Test/perlc.pm'} ) ) );

# Perl running the test, by full path: $^X can be a bare perl, found on a PATH
# the test may change before the perlc run
my $PERL = do {
    my $is_bare_name = ( File::Spec->splitpath($^X) )[1] eq '';
    my ($perl_on_path)
        = $is_bare_name
        ? grep {-f} map { File::Spec->catfile( $_, $^X ) } File::Spec->path
        : ();

    $perl_on_path // File::Spec->rel2abs($^X);
};

sub perlc_ok {
    my %args = @_;

    my $name = delete $args{name};

    my $perlc_run = _run_perlc(%args);

    my $is_passing = $perlc_run->{wait_status} == 0;

    $TEST_BUILDER->ok( $is_passing, $name // _default_name( assertion => 'perlc_ok', perlc_run => $perlc_run ) );

    if ( !$is_passing ) {
        my $summary = _format_wait_status( $perlc_run->{wait_status} );

        $TEST_BUILDER->diag( _format_failure( summary => $summary, perlc_run => $perlc_run ) );
    }

    return $is_passing;
}

sub perlc_no_warnings_ok {
    my %args = @_;

    my $name = delete $args{name};

    my $perlc_run = _run_perlc(%args);

    # perl's own last line on a clean check, as "perlc-1234.pl syntax OK"
    my $stderr_beyond_syntax_ok = $perlc_run->{stderr} =~ s/^ [^\n]+ [ ] syntax [ ] OK \n \z//xmr;

    my $is_passing = $perlc_run->{wait_status} == 0 && $stderr_beyond_syntax_ok eq '';

    $TEST_BUILDER->ok( $is_passing, $name // _default_name( assertion => 'perlc_no_warnings_ok', perlc_run => $perlc_run ) );

    if ( !$is_passing ) {
        my $summary
            = $perlc_run->{wait_status} != 0
            ? _format_wait_status( $perlc_run->{wait_status} )
            : 'perlc wrote to STDERR more than the syntax OK line';

        $TEST_BUILDER->diag( _format_failure( summary => $summary, perlc_run => $perlc_run ) );
    }

    return $is_passing;
}

# Run perlc as $^X <script>, never by its shebang, which names the perl that
# installed it.  Returns its wait status, STDOUT and STDERR.
sub _run_perlc {
    my %args = @_;

    my $lib     = delete $args{lib};
    my $options = delete $args{options} // [];
    my $perlc   = delete $args{perlc};

    confess "Unrecognized parameters: @{[ keys %args ]}" if keys %args;

    if ( defined $perlc ) {
        if ( !-f $perlc ) {
            confess "No perlc script at $perlc";
        }

    } else {
        ($perlc) = grep {-f} map { File::Spec->catfile( $_, 'perlc' ) } File::Spec->path
            or confess "No perlc script found on PATH; give its path as perlc => '/path/to/perlc'";
    }

    my @lib_args = defined $lib ? ( '--lib', $lib ) : ();

    # STDERR to a file, STDOUT through a pipe, so neither fills and blocks the
    # other; a file works on Windows, where select on pipes does not
    my $stderr_fh = File::Temp->new;

    my @perlc_command = ( $PERL, "-I$INSTALLED_LIB_DIR", $perlc, '--lib-print', @lib_args, @$options );

    my $pid = open3( my $stdin_fh, my $stdout_fh, '>&' . fileno $stderr_fh, @perlc_command );

    close $stdin_fh or confess "Unable to close perlc's STDIN: $!";

    my $stdout = do { local $/ = undef; <$stdout_fh> };

    waitpid $pid, 0;
    my $wait_status = $?;

    seek $stderr_fh, 0, 0;
    my $stderr = do { local $/ = undef; <$stderr_fh> };

    my %perlc_run = (
        wait_status => $wait_status,
        stdout      => $stdout,
        stderr      => $stderr,
    );

    return \%perlc_run;
}

# Assertion and the lib directory checked, from --lib-print's first line of
# STDOUT; the assertion alone if perlc failed before finding one
sub _default_name {
    my %args = @_;

    my $assertion = delete $args{assertion} // confess 'assertion is required';
    my $perlc_run = delete $args{perlc_run} // confess 'perlc_run is required';

    confess "Unrecognized parameters: @{[ keys %args ]}" if keys %args;

    my ($printed_lib) = $perlc_run->{stdout} =~ /\A ([^\n]+) \n/x;

    my $default_name = defined $printed_lib ? "$assertion $printed_lib" : $assertion;

    return $default_name;
}

sub _format_wait_status {
    my ($wait_status) = @_;

    my $signal      = $wait_status & 127;
    my $exit_status = $wait_status >> 8;

    my $formatted_wait_status
        = $signal
        ? "perlc died with signal $signal"
        : "perlc exited $exit_status";

    return $formatted_wait_status;
}

# Summary, then each of STDOUT and STDERR perlc wrote, one line of it per line
sub _format_failure {
    my %args = @_;

    my $summary   = delete $args{summary}   // confess 'summary is required';
    my $perlc_run = delete $args{perlc_run} // confess 'perlc_run is required';

    confess "Unrecognized parameters: @{[ keys %args ]}" if keys %args;

    my $formatted_failure = "  $summary\n";

    for my $stream (qw(STDOUT STDERR)) {
        my $output = $perlc_run->{ lc $stream };

        next if $output eq '';

        my $indented_output = $output =~ s/^/    /gmr;

        $formatted_failure .= "  $stream:\n" . $indented_output;
        $formatted_failure .= "\n" if $output !~ /\n\z/;
    }

    return $formatted_failure;
}

1;

__END__

=head1 NAME

Test::perlc - Compile check a repository with perlc from its test suite

=head1 SYNOPSIS

    # t/00-perlc.t
    use Test::More tests => 1;
    use Test::perlc;

    perlc_no_warnings_ok() or BAIL_OUT('perlc compile check failed');

=head1 DESCRIPTION

Runs L<perlc> as a test, so a repository's compile check can be the first test of its run.  Where the rest of the run isn't worth the time if the code doesn't compile, bail out as above; the assertions themselves never do.

Each assertion runs the C<perlc> script and records one result.  A pass prints nothing more.  A failure shows how perlc exited, then its STDOUT and STDERR, as STDOUT holds what is worth having then, such as a SortShuffle seed or the --verbose list of packages, whose last one raised the exception.  Every failure is a failed test, an invalid command line or F<.perlcrc> included.

=head1 FUNCTIONS

Both are exported by default, take the same named arguments, and return true on a pass.

=head2 perlc_ok

    perlc_ok( %args );

Passes when perlc exits 0, its own measure of success.

=head2 perlc_no_warnings_ok

    perlc_no_warnings_ok( %args );

Passes when perlc exits 0 and writes nothing to STDERR but perl's one C<syntax OK> line.  Any warning fails it, as does any notice from perlc that needs attention, such as an out-of-date F<.perlcrc>.  See EXIT STATUS in L<perlc>.

=head2 Arguments

=over 4

=item lib

The lib directory to check, passed to perlc as --lib.  Without it, perlc finds the lib directory from the working directory, which under C<prove> is the repository root.  A repository with several lib directories calls the assertion once for each.

=item options

A reference to a list of other perlc options, such as C<[ '--isolated-namespace-require' ]>.

=item name

The test name.  It defaults to the assertion and the lib directory checked, such as C<perlc_ok /path/to/lib>, or the assertion alone if perlc failed before it found the lib directory.

=item perlc

The path to the C<perlc> script, such as F<local/bin/perlc> under Carton.  It defaults to the first C<perlc> on C<PATH>.  If there is none, the assertion dies.

=back

The script is always run by the perl running the test, never by its shebang line, and loads the App::perlc installed beside Test::perlc.  The assertions always pass --lib-print, for the default name.

=head1 EXAMPLES

A legacy repository with warnings starts with the looser check, and moves to C<perlc_no_warnings_ok> once they are fixed:

    perlc_ok() or BAIL_OUT('perlc compile check failed');

A package can compile only because one checked before it loaded what it uses.  To find such hidden dependencies, check in many shuffled orders, with a seed for each run, so the failing test's name gives the seed that repeats it:

    for my $seed (@seeds) {
        perlc_no_warnings_ok(
            options => [ '--plugin', "App::perlc::Plugin::SortShuffle=$seed" ],
            name    => "shuffled with seed $seed",
        );
    }

Each run is a full compile check, so many runs belong in a nightly job rather than the run that bails out.

=head1 SEE ALSO

L<perlc>, L<App::perlc::Plugin::SortShuffle>

=head1 AUTHOR

Miller Hall E<lt>tmhall@cpan.orgE<gt>

=head1 COPYRIGHT AND LICENSE

This software is copyright (c) 2026 by Miller Hall E<lt>tmhall@cpan.orgE<gt>.

This library is free software; you can redistribute it and/or modify it under
the same terms as Perl itself.

See L<https://dev.perl.org/licenses/>

=cut
