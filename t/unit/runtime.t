#!/usr/bin/env perl

use strict;
use warnings;

use Test2::V0;

plan 3;

use Capture::Tiny qw(capture_stdout);
use FindBin qw($Bin);
use Path::Tiny qw(path);
use lib "$Bin/../../lib";

use App::perlc::Runtime;

subtest 'lib_path before set_lib_path' => sub {
    plan 1;

    my $error     = dies { App::perlc::Runtime->lib_path };
    my ($message) = split /\n/, $error // '';

    my $expected_message = 'App::perlc::Runtime lib_path is read before the build sets it';

    like( $message, qr/\A\Q$expected_message\E[ ]at[ ]/x, 'confesses' );
};

subtest 'set_lib_path' => sub {
    plan 2;

    App::perlc::Runtime->set_lib_path('lib');

    is( App::perlc::Runtime->lib_path, path('lib')->absolute, 'lib_path is the dir made absolute' );

    App::perlc::Runtime->set_lib_path(undef);

    ok( dies { App::perlc::Runtime->lib_path }, 'undef unsets it' );
};

# Checked process loads it, so it must not bring in perlc's Moose
subtest 'loads without Moose' => sub {
    plan 1;

    my $loaded_files = capture_stdout {
        system $^X, "-I$Bin/../../lib", '-MApp::perlc::Runtime', '-e', 'print map {"$_\n"} sort keys %INC';
    };

    unlike( $loaded_files, qr/^Moose[.]pm$/m, 'Moose is not loaded' );
};
