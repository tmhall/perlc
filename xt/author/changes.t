#!/usr/bin/env perl

use strict;
use warnings;

use Test2::V0;

plan 2;

use CPAN::Changes       ();
use ExtUtils::MakeMaker ();
use FindBin qw($Bin);

use lib "$Bin/../../lib";
use App::perlc::Path qw(path);

# Every Changes entry sits under a category heading, so readers can tell what
# reaches them from what doesn't.  Most important to users first.
my @CATEGORIES = qw(Incompatible Added Changed Fixed Internal);

my $root = path("$Bin/../..")->realpath;

my $version = MM->parse_version( $root->child('lib/App/perlc.pm')->stringify );
my $changes = CPAN::Changes->load( $root->child('Changes')->stringify );

ok( $changes->release($version), "Changes has an entry for $version" )
    or diag 'Add an entry for the new version to the top of Changes.';

subtest 'every entry is under a category heading' => sub {
    my @releases = $changes->releases;
    plan 2 * @releases;

    my %is_category = map { $_ => 1 } @CATEGORIES;
    my $categories  = join ', ', map {"[$_]"} @CATEGORIES;

    # An entry outside any heading is in the group named ''
    for my $release (@releases) {
        my @groups         = $release->groups;
        my @unknown_groups = grep { !$is_category{$_} } @groups;

        ok( scalar @groups, $release->version . ' has an entry' );
        is( \@unknown_groups, [], $release->version . " puts every entry under one of $categories" )
            or diag 'Put each entry under one of the category headings.';
    }
};
