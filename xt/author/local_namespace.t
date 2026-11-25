#!/usr/bin/env perl

use strict;
use warnings;

use Test2::V0;

use FindBin qw($Bin);
use lib "$Bin/../lib";

use Local::CodeAudit qw(audit_lines);

# Test helpers in t/lib are under Local::, which perlmodlib keeps off CPAN, so
# none can hide a CPAN module of the same name from the tests.

plan 1;

audit_lines(
    name  => 'test helpers in t/lib are under Local::',
    files => qr{\At/lib/.+\.pm\z},
    rules => [
        {   name    => 'package outside Local::',
            pattern => qr/^ \s* package \s+ (?! Local:: ) \w/x,
        },
    ],
);
