package PerlcTest;

use strict;
use warnings;

BEGIN {
    our @EXPORT_OK = qw(
        git_in
        has_git
        make_git_repo
        make_repo
        new_perlc
        reset_singletons
        run_perlc
        run_perlc_in
        temp_dir
    );
}

use Capture::Tiny qw(capture);
use Exporter qw(import);
use FindBin qw($Bin);
use Path::Tiny qw(path);
use Test2::API qw(test2_add_callback_exit);
use Test::TempDir::Tiny qw(tempdir);    ## no code_audit (temp_dirs) temp_dir wraps it

use App::perlc;
use App::perlc::Perlcrc;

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
my $SCRIPT = $ROOT->child( 'bin', 'perlc' );

# The directory of the test file's temp_dirs, once one is made
my $TEST_TMP_DIR;

# Test::TempDir::Tiny keeps the temp_dirs silently, so name them at the end of
# a test file that fails, or of any test file when
# PERL_TEST_TEMPDIR_TINY_NOCLEANUP is set.  Its cleanup runs later, keeping
# them when the exit status is non-zero.  Test2 adds the failures to that
# status only after calling this, so they are checked here as Test2 will.
# They are kept only under tmp/, not when it falls back to the system temp
# directory, as when the tests are run from outside the checkout.
test2_add_callback_exit(
    sub {
        my ( $ctx, undef, $new_exit ) = @_;

        return if !$TEST_TMP_DIR || !-d $TEST_TMP_DIR || $TEST_TMP_DIR->parent->basename ne 'tmp';

        my $is_failing = $$new_exit || !$ctx->hub->is_passing;
        return if !$is_failing && !$ENV{PERL_TEST_TEMPDIR_TINY_NOCLEANUP};

        $ctx->diag("Test files kept in $TEST_TMP_DIR");

        return;
    }
);

# A new directory for test files, from Test::TempDir::Tiny: under tmp/ in the
# checkout, named for the test file and $label, and kept when the test fails
# so that its files can be examined.  git is stopped from searching above the
# test file's directory, so that a directory without a .git is not taken to
# be within the checkout of perlc.
#
#     my $dir = temp_dir('outer');
sub temp_dir {
    my ($label) = @_;

    my $dir = path( tempdir($label) );
    $TEST_TMP_DIR = $dir->parent;

    # Not local, as it is for the rest of the test file, and the git it runs
    $ENV{GIT_CEILING_DIRECTORIES} = $TEST_TMP_DIR->stringify;    ## no critic (RequireLocalizedPunctuationVars)

    return $dir;
}

# A repository in a new temp_dir.  $files maps each path relative to the
# repository to its content, and the .perlcrc that marks the directory as a
# repository is empty unless given.
#
#     my $repo = make_repo( { 'Foo.pm' => "package Foo;\n1;\n" } );
sub make_repo {
    my ($files) = @_;

    my $repo = temp_dir('repo');

    my %files = ( '.perlcrc' => '', %{ $files || {} } );

    for my $file ( sort keys %files ) {
        $repo->child($file)->touchpath->spew_utf8( $files{$file} );
    }

    return $repo;
}

# True when git can be run, which make_git_repo needs
sub has_git {
    my ( undef, undef, $exit ) = capture { system 'git', '--version' };

    return $exit == 0;
}

# A git repository in a new temp_dir.  $files maps each path relative to the
# repository to its content, and every file is added to the index, so that git
# ls-files lists it.  There is no .perlcrc unless given.  With separate_git_dir,
# the .git is a file pointing to the git directory, as in a worktree or
# submodule.
#
#     my $repo = make_git_repo( { 'lib/Foo.pm' => "package Foo;\n1;\n" } );
sub make_git_repo {
    my ( $files, %opt ) = @_;

    my $repo = temp_dir('git_repo');

    for my $file ( sort keys %{ $files || {} } ) {
        $repo->child($file)->touchpath->spew_utf8( $files->{$file} );
    }

    my @separate = $opt{separate_git_dir} ? ( '--separate-git-dir', $repo->child('gitdir') ) : ();

    for my $git_args ( [ '-c', 'init.defaultBranch=main', 'init', '-q', @separate, $repo ],
        [ '-C', $repo, 'add', '-A', '--', '.', ':!gitdir' ] )
    {
        my ( undef, $stderr, $exit ) = capture { system 'git', @$git_args };

        die "Unable to make a git repository in $repo: $stderr" if $exit;
    }

    return $repo;
}

# Run git in $repo with @args, dying if it fails.  Commits are made with a
# fixed identity, as the machine running the tests may have none.
#
#     git_in( $repo, qw(checkout -q -b feature) );
sub git_in {
    my ( $repo, @args ) = @_;

    my ( undef, $stderr, $exit ) = capture {
        system 'git', '-c', 'user.name=perlc', '-c', 'user.email=perlc@example.com', '-C', $repo, @args;
    };

    die "git @args failed in $repo: $stderr" if $exit;

    return;
}

# Run bin/perlc in a new process with @args, returning a hash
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

# run_perlc with the cwd changed to $dir, as when perlc is run from within a
# repository without --repository
sub run_perlc_in {
    my ( $dir, @args ) = @_;

    my $cwd = Path::Tiny->cwd;

    chdir $dir or die "chdir $dir: $!";
    my $result = eval { run_perlc(@args) };
    my $error  = $@;
    chdir $cwd or die "chdir $cwd: $!";

    die $error if $error;

    return $result;
}

# Clear App::perlc, its Perlcrc, and every plugin singleton, so that
# nothing carries over between tests in the same process.
sub reset_singletons {
    for my $class ( 'App::perlc', 'App::perlc::Perlcrc', grep {/\AApp::perlc::Plugin::\w+\z/x} loaded_classes() ) {
        $class->_clear_instance if $class->can('_clear_instance');
    }

    return;
}

# The packages loaded so far, from %INC
sub loaded_classes {
    return map { s{/}{::}gr =~ s{\.pm\z}{}r } grep {/\.pm\z/} keys %INC;
}

# A fresh App::perlc for the repository $repo, for testing in process,
# with @argv parsed as its command line.
sub new_perlc {
    my ( $repo, @argv ) = @_;

    reset_singletons();

    my $perlc = App::perlc->initialize( argv => \@argv );
    $perlc->repository_path($repo);

    return $perlc;
}

1;

__END__
