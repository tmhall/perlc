#!/usr/bin/env perl

use strict;
use warnings;

use Test2::V0;

use Test::CodeAudit;

# Every test makes temp dirs with t/lib/Local/PerlcTest.pm's temp_dir, kept under tmp/
# on failure, not its own, removed before its files can be examined.

plan 1;

# Comments may name what they don't use.  ## no code_audit (temp_dirs) excuses
# a line, best followed by the reason.
my $comment_or_excused_line = qr/^[ \t]*\#|\#\#[ \t]*no[ \t]+code_audit[ \t]*\(temp_dirs\)/x;

code_audit_ok(
    name         => 'tests make their temp directories with temp_dir',
    paths        => 't',
    include_exts => [qw(t pm)],
    rules        => [
        {   name                => 'Path::Tiny->tempdir or ->tempfile',
            pattern             => qr/\bPath::Tiny\s*->\s*temp(?:dir|file)\b/x,
            unless_line_matches => $comment_or_excused_line,
        },
        {   name                => 'tempdir or tempfile imported from Path::Tiny',
            pattern             => qr/^\s*use\s+Path::Tiny\b.*\btemp(?:dir|file)\b/x,
            unless_line_matches => $comment_or_excused_line,
        },
        {   name                => 'File::Temp',
            pattern             => qr/\bFile::Temp\b/,
            unless_line_matches => $comment_or_excused_line,
        },
        {   name                => 'Test::TempDir::Tiny, other than through temp_dir',
            pattern             => qr/\bTest::TempDir::Tiny\b/x,
            unless_line_matches => $comment_or_excused_line,
        },
    ],
);
