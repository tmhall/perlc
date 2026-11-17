#!/usr/bin/env perl

use strict;
use warnings;

use Test2::V0;

use Config;
use File::Spec;
use FindBin qw($Bin);
use lib "$Bin/../lib", "$Bin/../../lib";

use Path::Tiny qw(path);

use PerlcTest qw(has_git make_git_repo run_perlc_in temp_dir);

plan 5;

# Running perlc where it cannot choose the repository.  Each error says why,
# lists any candidates, and says what to do, before the usage.

# Run from a checkout, perlc's own lib is in @INC, and is a candidate there
# when it has a .perlcrc.  A distribution leaves the .perlcrc out.
my $HAS_OWN_LIB_IN_INC = path($Bin)->parent(2)->child( 'lib', '.perlcrc' )->exists;

sub module {
    my $pkg = shift;

    return "package $pkg;\n1;\n";
}

# The message of the error in $stderr, before the usage
sub message {
    my $stderr = shift;

    my $message = $stderr =~ s/\n\nUsage:.*\z//sr;

    return $message;
}

# The result of perlc run in $dir, with @inc alone in PERL5LIB
sub run_perlc_with_inc {
    my ( $dir, @inc ) = @_;

    local $ENV{PERL5LIB} = join $Config{path_sep}, @inc;

    return run_perlc_in( $dir, '--config-list' );
}

subtest 'several lib directories with a .perlcrc from the cwd' => sub {
    plan 2;

    my $dir = temp_dir('cwd')->realpath;
    $dir->child( $_, '.perlcrc' )->touchpath for qw(b a);

    my $result = run_perlc_in($dir);

    isnt( $result->{exit}, 0, 'exits non-zero' );
    is( message( $result->{stderr} ),
        "Found several lib directories with a .perlcrc from the cwd:\n"
            . "    $dir/a\n"
            . "    $dir/b\n"
            . 'Choose one with --repository.',
        'lists them, sorted, and what to do'
      );
};

subtest 'no lib directory with a majority of the modules in git' => sub {
    skip_all 'git is not available' if !has_git();

    plan 2;

    my $repo = make_git_repo(
        {   'a/lib/A.pm' => module('A'),
            'b/lib/B.pm' => module('B'),
        }
    )->realpath;

    my $result = run_perlc_in($repo);

    isnt( $result->{exit}, 0, 'exits non-zero' );
    is( message( $result->{stderr} ),
        "No lib directory holds most of the modules in the git repository at $repo:\n"
            . "    $repo/a/lib\n"
            . "    $repo/b/lib\n"
            . 'Choose one with --repository, and save it with --config-add.',
        'lists the lib directories, and what to do'
      );
};

subtest 'no lib directory from the modules in git' => sub {
    skip_all 'git is not available' if !has_git();

    plan 2;

    my $repo = make_git_repo( { 'README' => "Not perl\n" } )->realpath;

    my $result = run_perlc_in($repo);

    isnt( $result->{exit}, 0, 'exits non-zero' );
    is( message( $result->{stderr} ),
        "Found no lib directory from the modules in the git repository at $repo.\n"
            . 'Choose the lib directory with --repository.',
        'says why, and what to do'
      );
};

# The root directory is in no repository
subtest 'several lib directories with a .perlcrc in @INC' => sub {
    plan 2;

    my @repos = map { temp_dir('inc')->realpath } 1 .. 2;

    for my $repo (@repos) {
        $repo->child('Foo.pm')->spew_utf8( module('Foo') );
        $repo->child('.perlcrc')->spew_utf8("namespaces:\n  - Foo\n");
    }

    my $result = run_perlc_with_inc( File::Spec->rootdir, @repos );

    my $heading = "Found several lib directories with a .perlcrc in \@INC, as the cwd is in no repository:\n";
    my $rest    = join( '', map {"    $_\n"} @repos ) . 'Choose one with --repository.';

    isnt( $result->{exit}, 0, 'exits non-zero' );

    # Allowing perlc's own lib first, when run from a checkout
    like( message( $result->{stderr} ), qr/\A\Q$heading\E (?:\ {4}.+\n)? \Q$rest\E\z/x, 'lists them, and what to do' );
};

subtest 'no repository from the cwd or @INC' => sub {
    skip_all q{perlc's own lib is in @INC when run from a checkout} if $HAS_OWN_LIB_IN_INC;

    plan 2;

    my $result = run_perlc_with_inc( File::Spec->rootdir );

    isnt( $result->{exit}, 0, 'exits non-zero' );
    is( message( $result->{stderr} ),
        "Found no repository: the cwd is in none, and \@INC holds no lib directory with a .perlcrc.\n"
            . 'Choose one with --repository.',
        'says why, and what to do'
      );
};
