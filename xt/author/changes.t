#!/usr/bin/env perl

use strict;
use warnings;

use Test2::V0;

plan 2;

use CPAN::Changes       ();
use ExtUtils::MakeMaker ();
use FindBin qw($Bin);
use Path::Tiny qw(path);

# Every Changes entry sits under a category heading, so readers can tell what
# reaches them from what doesn't.  Most important to users first.
my @CATEGORIES = qw(Incompatible Added Changed Fixed Internal);

my $root = path("$Bin/../..")->realpath;

my $version = MM->parse_version( $root->child('lib/App/perlc.pm')->stringify );
my $changes = CPAN::Changes->load( $root->child('Changes')->stringify );

subtest 'the current version' => sub {
    plan 2;

    my $release = $changes->release($version);
    ok( $release, "Changes has an entry for $version" ) or return;

    my @groups = grep {length} $release->groups;
    ok( scalar @groups, "the $version entry has a category heading" );
};

subtest 'every heading is a category' => sub {
    my @releases = $changes->releases;
    plan scalar @releases;

    my %is_category = map { $_ => 1 } @CATEGORIES;

    for my $release (@releases) {
        my @unknown_groups = grep { length && !$is_category{$_} } $release->groups;
        is( \@unknown_groups, [], $release->version . ' uses only ' . join( ', ', @CATEGORIES ) );
    }
};
