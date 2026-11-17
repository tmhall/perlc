#!/usr/bin/env perl

use strict;
use warnings;

## no critic (RequireExtendedFormatting) the patterns match literal messages

use Test2::V0;

use FindBin qw($Bin);
use lib "$Bin/../lib", "$Bin/../../lib";

use PerlcTest qw(has_git make_git_repo run_perlc_in);

skip_all 'git is not available' if !has_git();

plan 3;

# Running perlc from within a git repository that has no .perlcrc

sub module {
    my $pkg = shift;

    return "package $pkg;\nuse strict;\nuse warnings;\n1;\n";
}

subtest 'the lib directory is found from the modules' => sub {
    plan 9;

    my $repo = make_git_repo(
        {   'lib/Foo.pm'      => module('Foo'),
            'lib/Foo/Bar.pm'  => module('Foo::Bar'),
            't/lib/Helper.pm' => "package Helper;\ndie 'not compile checked';\n",
        }
    );

    my $result = run_perlc_in( $repo->child( 'lib', 'Foo' ), '--verbose' );
    is( $result->{exit}, 0, 'the compile check passes' ) or diag $result->{stderr};
    like( $result->{stdout}, qr/Foo::Bar/,                                         'the lib directory is compile checked' );
    like( $result->{stderr}, qr/found from the modules in the git repository at /, 'says how it was found' );
    like( $result->{stderr}, qr/--config-add to save it/,                          'and how to save it' );

    $result = run_perlc_in( $repo, '--config-add' );
    is( $result->{exit}, 0, '--config-add exits 0' ) or diag $result->{stderr};
    ok( $repo->child( 'lib', '.perlcrc' )->exists, 'saves the .perlcrc in the lib directory' );
    unlike( $result->{stderr}, qr/found from the modules/, 'without the notice, as it is being saved' );

    $result = run_perlc_in( $repo->child( 'lib', 'Foo' ) );
    is( $result->{exit}, 0, 'the compile check passes once saved' ) or diag $result->{stderr};
    unlike( $result->{stderr}, qr/found from the modules/, 'found from the .perlcrc, without the notice' );
};

subtest 'no modules is an error' => sub {
    plan 2;

    my $repo = make_git_repo( { 'README' => "Not perl\n" } );

    my $result = run_perlc_in($repo);
    isnt( $result->{exit}, 0, 'exits non-zero' );
    like( $result->{stderr}, qr/Unable to determine --repository from the modules in the git repository at /, 'explains why' );
};

subtest 'no lib directory with a majority is an error' => sub {
    plan 3;

    my $repo = make_git_repo(
        {   'a/lib/A.pm' => module('A'),
            'b/lib/B.pm' => module('B'),
        }
    );

    my $result = run_perlc_in($repo);
    isnt( $result->{exit}, 0, 'exits non-zero' );
    like( $result->{stderr}, qr/no lib directory holds most of the modules in the git repository/, 'explains why' );
    like( $result->{stderr}, qr{a/lib, \S+b/lib},                                                  'lists the lib directories' );
};
