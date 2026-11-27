#!/usr/bin/env perl

use strict;
use warnings;

use Test2::V0;

use Test::CodeAudit;

# Test helpers in t/lib are under Local::, which perlmodlib keeps off CPAN, so
# none can hide a CPAN module of the same name from the tests.

plan 1;

code_audit_ok(
    name         => 'test helpers in t/lib are under Local::',
    paths        => 't/lib',
    include_exts => ['pm'],
    rules        => [
        {   name    => 'package outside Local::',
            pattern => qr/^ \s* package \s+ (?! Local:: ) \w/x,
        },
    ],
);
