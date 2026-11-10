#!/usr/bin/env perl

use strict;
use warnings;

use FindBin qw($Bin);
use Path::Tiny qw(path);

use Test2::V0;

# Checks that every test in the MANIFEST makes its temp directories with
# temp_dir from t/lib/PerlcTest.pm, which keeps them under tmp/ when the test
# fails, rather than with a temp directory of its own that is removed before
# its files can be examined.  Comment lines are not checked.
#
# This file is not checked, as its patterns name what they look for.

my $root = path($Bin)->parent(2)->realpath;
my $self = path(__FILE__)->realpath->relative($root)->stringify;

# Each rule is a pattern for a line, and the files allowed to match it
my @rules = (
    {   name    => 'Path::Tiny->tempdir or ->tempfile',
        pattern => qr/\bPath::Tiny\s*->\s*temp(?:dir|file)\b/x,
    },
    {   name    => 'tempdir or tempfile imported from Path::Tiny',
        pattern => qr/^\s*use\s+Path::Tiny\b.*\btemp(?:dir|file)\b/x,
    },
    {   name    => 'File::Temp',
        pattern => qr/\bFile::Temp\b/,
    },
    {   name    => 'Test::TempDir::Tiny, other than through temp_dir',
        pattern => qr/\bTest::TempDir::Tiny\b/x,
        allowed => { 't/lib/PerlcTest.pm' => 1 },
    },
);

my @manifest = map { m{\A(\S+)} ? $1 : () } $root->child('MANIFEST')->lines_utf8( { chomp => 1 } );

my @files = grep { m{\At/.+\.(?:t|pm)\z} && $_ ne $self } @manifest;

plan 1 + @files;

# None would mean the parse of the MANIFEST has gone wrong, and would
# otherwise pass with nothing checked
ok( scalar @files, 'the MANIFEST lists tests' );

for my $file (@files) {
    my @found;
    my $line_number = 0;

    for my $line ( $root->child($file)->lines_utf8 ) {
        $line_number++;

        next if $line =~ /^\s*#/;

        for my $rule (@rules) {
            next if $rule->{allowed}{$file};

            push @found, "line $line_number: $rule->{name}" if $line =~ $rule->{pattern};
        }
    }

    ok( !@found, "$file makes its temp directories with temp_dir" ) or diag join "\n", @found;
}
