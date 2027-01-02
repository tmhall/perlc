#!/usr/bin/env perl

use strict;
use warnings;

use Test2::V0;

plan 2;

use Capture::Tiny qw(capture);
use FindBin qw($Bin);
use lib "$Bin/../lib", "$Bin/../../lib";

use App::perlc::Path qw(path);

use Local::NamedArgs;
use Local::PerlcTest qw(
    make_lib_dir
    run_perlc
    temp_dir
);

# A copy of the generated script, as made to debug a module without a later run
# of perlc overwriting it

my %lib_files = map { ( "Foo/$_.pm" => "package Foo::$_;\n1;\n" ) } qw(A B C);

subtest 'a copy with a line added' => sub {
    my $script   = generate_script( make_lib_dir( \%lib_files ) );
    my $copy_dir = temp_dir('copy');
    my $copy     = $copy_dir->child('copy.pl');

    ( my $edited_code = $script->slurp_utf8 ) =~ s/^(?=BEGIN[ ].*[ ]use[ ]Foo::B[ ])/BEGIN { \$DB::single = 1; }\n/mx
        or die "No line uses Foo::B in $script";

    $copy->spew_utf8($edited_code);

    my @cases = (
        {   test_name => 'run with its full path',
            run       => sub { check_script($copy) },
        },
        {   test_name => 'run from its directory by its bare name',
            run       => sub { check_script_in( $copy_dir, $copy->basename ) },
        },
    );

    plan 2 * @cases;

    for my $case (@cases) {
        my $args      = Local::NamedArgs->new(%$case);
        my $test_name = $args->get_r('test_name');
        my $run       = $args->get_r('run');

        $args->done;

        my $result = $run->();

        is( $result->{exit},               0,                          "$test_name: passes" ) or diag $result->{stderr};
        is( [ checked_packages($result) ], [qw(Foo::A Foo::B Foo::C)], "$test_name: checks each package" );
    }
};

subtest 'a copy of a script since replaced, with another list of modules' => sub {
    plan 3;

    my $lib_dir = make_lib_dir( \%lib_files );
    my $script  = generate_script($lib_dir);
    my $copy    = temp_dir('copy')->child('copy.pl');

    $copy->spew_utf8( $script->slurp_utf8 );

    # Sorted before Foo::B, so its line and Foo::C's move down
    $lib_dir->child('Foo/AA.pm')->spew_utf8("package Foo::AA;\n1;\n");

    is( generate_script($lib_dir)->stringify, $script->stringify, 'the script is replaced' );

    my $result = check_script($copy);

    is( $result->{exit},               0,                          'the copy passes' ) or diag $result->{stderr};
    is( [ checked_packages($result) ], [qw(Foo::A Foo::B Foo::C)], 'checking its own packages' );
};

# Script perlc generates for $lib_dir, which prints each package it checks
sub generate_script {
    my ($lib_dir) = @_;

    my $result = run_perlc( '--lib', $lib_dir, '--script-only', '--script-id', 'copied', '--verbose' );

    chomp( my $script = $result->{stdout} );

    return path($script);
}

# perl -c on $script, as by hand
sub check_script {
    my ($script) = @_;

    my ( $stdout, $stderr, $status ) = capture { system $^X, '-wc', "$script"; $? };

    my $result = {
        stdout => $stdout,
        stderr => $stderr,
        exit   => $status >> 8,
    };

    return $result;
}

# check_script with cwd $dir
sub check_script_in {
    my ( $dir, $script ) = @_;

    my $cwd = App::perlc::Path->cwd;

    chdir $dir or die "chdir $dir: $!";
    my $result = check_script($script);
    chdir $cwd or die "chdir $cwd: $!";

    return $result;
}

# Packages --verbose printed, in order
sub checked_packages {
    my ($result) = @_;

    my @checked_packages = $result->{stdout} =~ /^[ ]+(Foo::\w+)\n/mgx;

    return @checked_packages;
}
