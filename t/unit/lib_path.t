#!/usr/bin/env perl

use strict;
use warnings;

use Test2::V0;

plan 2;

use Path::Tiny qw(path);

use App::perlc::LibPath;

subtest 'lib_path before set_lib_path' => sub {
    plan 1;

    my $error     = dies { App::perlc::LibPath::lib_path() };
    my ($message) = split /\n/, $error // '';

    my $expected_message = 'App::perlc::LibPath lib_path is read before it is set';

    like( $message, qr/\A\Q$expected_message\E[ ]at[ ]/x, 'confesses' );
};

subtest 'set_lib_path' => sub {
    plan 2;

    App::perlc::LibPath::set_lib_path('lib');

    is( App::perlc::LibPath::lib_path(), path('lib')->absolute->stringify, 'lib_path is the dir made absolute, as a string' );

    App::perlc::LibPath::set_lib_path(undef);

    ok( dies { App::perlc::LibPath::lib_path() }, 'undef unsets it' );
};
