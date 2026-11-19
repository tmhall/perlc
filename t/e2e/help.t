#!/usr/bin/env perl

use strict;
use warnings;

## no critic (RequireExtendedFormatting) the patterns match literal messages

use Test2::V0;

plan 4;

use FindBin qw($Bin);
use lib "$Bin/../lib", "$Bin/../../lib";

use Local::PerlcTest qw(make_repo run_perlc run_perlc_in temp_dir);

my %files = (
    'Foo.pm'   => "package Foo;\nuse strict;\nuse warnings;\n1;\n",
    '.perlcrc' => "---\ncustom_options:\n  testdb:\n    description: 'Point to the test db'\n",
);

subtest 'each spelling prints the help' => sub {
    my @flags = qw(--help -? -h --usage);

    plan scalar @flags;

    my $repo = make_repo( \%files );

    for my $flag (@flags) {
        subtest $flag => sub {
            plan 3;

            my $result = run_perlc( '--repository', $repo, $flag );
            is( $result->{exit}, 0, 'exits 0' ) or diag $result->{stderr};
            like( $result->{stdout}, qr/\AUsage: perlc \[options\]/,         'prints our usage, not MooseX::Getopt\'s' );
            like( $result->{stdout}, qr/--ignore -i <value>\.\.\.\s+Ignore/, 'summarises the options' );
        };
    }
};

subtest 'lists the config options saved in the .perlcrc' => sub {
    plan 3;

    my $repo   = make_repo( \%files );
    my $result = run_perlc( '--repository', $repo, '--help' );
    is( $result->{exit}, 0, 'exits 0' ) or diag $result->{stderr};
    like( $result->{stdout}, qr/^Config options saved in \Q$repo\E\/\.perlcrc:$/m, 'under a heading naming the .perlcrc' );
    like( $result->{stdout}, qr/^\s+--testdb\s+Point to the test db$/m,            'with its description' );
};

subtest 'wins over an unknown option' => sub {
    plan 3;

    my $repo   = make_repo( \%files );
    my $result = run_perlc( '--repository', $repo, '--no-such-option', '--help' );
    is( $result->{exit}, 0, 'exits 0' ) or diag $result->{stderr};
    like( $result->{stdout}, qr/\AUsage: perlc \[options\]/, 'prints the usage' );
    unlike( $result->{stderr}, qr/Unknown argument/, 'without rejecting the unknown option' );
};

subtest 'wins over an error finding the repository' => sub {
    plan 2;

    my $dir = temp_dir('two_repos');
    # Two repos in cwd, so neither can be chosen
    for my $repo_name (qw(one two)) {
        $dir->child("$repo_name/.perlcrc")->touchpath;
    }

    my $result = run_perlc_in( $dir, '--help' );
    is( $result->{exit}, 0, 'exits 0' ) or diag $result->{stderr};
    like( $result->{stdout}, qr/\AUsage: perlc \[options\]/, 'prints the usage' );
};
