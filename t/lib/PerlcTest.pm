package PerlcTest;

use strict;
use warnings;

BEGIN {
    our @EXPORT_OK = qw(
        make_repo
        new_perlc
        reset_singletons
        run_perlc
    );
}

use Capture::Tiny qw(capture);
use Exporter qw(import);
use FindBin qw($Bin);
use Path::Tiny qw(path);

use MyCompileCheck;
use MyCompileCheck::Perlcrc;

# Shared helpers for the tests under t/.  Load with:
#
#     use FindBin qw($Bin);
#     use lib "$Bin/../lib", "$Bin/../../lib";
#     use PerlcTest qw(make_repo run_perlc);
#
# Every test file declares its plan, and so does every subtest, before its
# first assertion, rather than relying on done_testing.  A plan catches
# assertions that silently never ran, such as an early return.  A subtest
# looping over an array of cases plans from that array, so adding a case
# needs no change to the count:
#
#     plan 3;
#
#     subtest 'name' => sub {
#         plan 2;
#         ...
#     };
#
#     subtest 'table' => sub {
#         my @cases = ( ... );
#
#         plan scalar @cases;
#
#         for my $case (@cases) { ... }
#     };

my $ROOT   = path(__FILE__)->parent(3)->realpath;
my $SCRIPT = $ROOT->child( 'bin', 'perl_compile_check.pl' );

# A repository in a new temp directory, removed when the returned Path::Tiny
# goes out of scope.  $files maps each path relative to the repository to its
# content, and the .perlcrc that marks the directory as a repository is empty
# unless given.
#
#     my $repo = make_repo( { 'Foo.pm' => "package Foo;\n1;\n" } );
sub make_repo {
    my ($files) = @_;

    my $repo = Path::Tiny->tempdir( TEMPLATE => 'perlc_test_XXXXXX' );

    my %files = ( '.perlcrc' => '', %{ $files || {} } );

    for my $file ( sort keys %files ) {
        $repo->child($file)->touchpath->spew_utf8( $files{$file} );
    }

    return $repo;
}

# Run bin/perl_compile_check.pl in a new process with @args, returning a hash
# of its stdout, stderr, and exit status.  A subprocess is needed whenever the
# code under test exits, as pod2usage and the --config-* options do.
sub run_perlc {
    my @args = @_;

    my ( $stdout, $stderr, $exit ) = capture {
        system $^X, $SCRIPT->stringify, @args;
        $? >> 8;
    };

    return {
        stdout => $stdout,
        stderr => $stderr,
        exit   => $exit,
    };
}

# Clear MyCompileCheck, its Perlcrc, and every plugin singleton, so that
# nothing carries over between tests in the same process.
sub reset_singletons {
    for my $class ( 'MyCompileCheck', 'MyCompileCheck::Perlcrc', grep {/\AMyCompileCheck::Plugin::\w+\z/} loaded_classes() ) {
        $class->_clear_instance if $class->can('_clear_instance');
    }

    return;
}

# The packages loaded so far, from %INC
sub loaded_classes {
    return map { s{/}{::}gr =~ s{\.pm\z}{}r } grep {/\.pm\z/} keys %INC;
}

# A fresh MyCompileCheck for the repository $repo, for testing in process,
# with @argv parsed as its command line.
sub new_perlc {
    my ( $repo, @argv ) = @_;

    reset_singletons();

    my $perlc = MyCompileCheck->initialize( argv => \@argv );
    $perlc->repository_path($repo);

    return $perlc;
}

1;

__END__
