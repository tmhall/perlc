#!/usr/bin/env perl

use strict;
use warnings;

use Test2::V0;

plan 2;

use Capture::Tiny qw(capture);
use FindBin qw($Bin);

use lib "$Bin/../../lib";
use App::perlc::Path qw(path);

# Every commit .git-blame-ignore-revs lists is in HEAD's history.  One that
# isn't, such as a branch's commit that a squash or rebase merge replaced,
# skips nothing in git blame.  Needs the full history: CI's checkout of the
# latest Perl fetches it.

my $root = path("$Bin/../..")->realpath;

my @revs = grep { !/\A\s*(?:\#|\z)/ } $root->child('.git-blame-ignore-revs')->lines_utf8( { chomp => 1 } );

ok( scalar @revs, '.git-blame-ignore-revs lists a commit' );

subtest 'every listed commit is in the history of HEAD' => sub {
    plan scalar @revs;

    for my $rev (@revs) {
        my ( $stdout, $stderr, $exit ) = capture {
            system 'git', '-C', $root->stringify, 'merge-base', '--is-ancestor', $rev, 'HEAD';
        };
        ok( $exit == 0, "$rev is in the history of HEAD" )
            or diag $stderr, 'List the commit as it is on main. A shallow clone needs the full history.';
    }
};
