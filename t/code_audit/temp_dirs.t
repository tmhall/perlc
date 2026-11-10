#!/usr/bin/env perl

use strict;
use warnings;

use Test2::V0;

use FindBin qw($Bin);
use lib "$Bin/../lib";

use CodeAudit qw(audit_lines);

# Checks that every test makes its temp directories with temp_dir from
# t/lib/PerlcTest.pm, which keeps them under tmp/ when the test fails, rather
# than with a temp directory of its own that is removed before its files can
# be examined.

plan 1;

audit_lines(
    name  => 'tests make their temp directories with temp_dir',
    files => qr{\At/.+\.(?:t|pm)\z},
    rules => [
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
        },
    ],
);
