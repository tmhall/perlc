#!/usr/bin/env perl

use strict;
use warnings;

use Test2::V0;

plan 5;

use FindBin qw($Bin);
use lib "$Bin/../lib", "$Bin/../../lib";

use PerlcTest qw(
    new_perlc
    make_repo
    run_perlc
);

use App::perlc::RelativeFile;

# Repo: Foo.pm, Foo/Bar.pm, Foo/Baz/Qux.pm; so namespaces Foo:: and Foo::Baz::
my $repo = make_repo(
    {   'Foo.pm'         => "package Foo;\n1;\n",
        'Foo/Bar.pm'     => "package Foo::Bar;\n1;\n",
        'Foo/Baz/Qux.pm' => "package Foo::Baz::Qux;\n1;\n",
    }
);

my $repository_path = $repo->absolute;

new_perlc($repo);

subtest 'new([invalid args])' => sub {
    my @cases = (    #
        [ [],                                 'value, file or pkg is required' ],
        [ [ pkg => undef ],                   'value, file or pkg is required' ],
        [ [ value => 'Foo' ],                 'option is required with value' ],
        [ [ value => 'Foo', pkg => 'Foo' ],   'only one of value, file and pkg may be given, got: value, pkg' ],
        [ [ file => 'Foo.pm', pkg => 'Foo' ], 'only one of value, file and pkg may be given, got: file, pkg' ],
    );

    plan scalar @cases;

    for my $case (@cases) {
        my ( $args, $expected_message ) = @$case;

        confesses_like( $args, $expected_message );
    }
};

subtest 'new(value => ?, ...)' => sub {
    my @cases = (

        # value         pkg           file          is_namespace basename
        [ 'Foo',        'Foo',        'Foo.pm',     F(), 'Foo.pm' ],
        [ 'Foo::Bar',   'Foo::Bar',   'Foo/Bar.pm', F(), 'Bar.pm' ],
        [ 'Foo::',      'Foo::',      'Foo',        T(), 'Foo' ],
        [ 'Foo::Baz::', 'Foo::Baz::', 'Foo/Baz',    T(), 'Baz' ],
        [ 'Foo.pm',     'Foo',        'Foo.pm',     F(), 'Foo.pm' ],
        [ 'Foo/Bar.pm', 'Foo::Bar',   'Foo/Bar.pm', F(), 'Bar.pm' ],
        [ 'Foo/',       'Foo::',      'Foo',        T(), 'Foo' ],
        [ 'Foo/Baz',    'Foo::Baz::', 'Foo/Baz',    T(), 'Baz' ],
        [ './Foo/Baz/', 'Foo::Baz::', 'Foo/Baz',    T(), 'Baz' ],
    );

    # A bad value is the user's: usage error naming the option, from bin/perlc
    my @error_cases = (
        [ [ '--ignore',             'Nope' ],        "--ignore Nope does not match anything in $repository_path" ],
        [ [ '--ignore',             '/etc/Foo.pm' ], '--ignore path must be relative to the repository: /etc/Foo.pm' ],
        [ [ '--ignore',             '../Foo.pm' ],   '--ignore path must be relative to the repository: ../Foo.pm' ],
        [ [ '--isolated-namespace', 'Foo.pm' ],      '--isolated-namespace Foo.pm must be a namespace or directory, not a file' ],
    );

    plan @cases + 2 + 2 * @error_cases;

    for my $case (@cases) {
        my ( $value, @expected ) = @$case;

        is_relative_file( [ option => '--test', value => $value ], @expected );
    }

    # is_namespace makes a package a namespace
    is( App::perlc::RelativeFile->new( option => '--test', value => 'Foo::Baz', is_namespace => 1 )->pkg,
        'Foo::Baz::', 'is_namespace: package' );
    is( App::perlc::RelativeFile->new( option => '--test', value => 'Foo/Baz', is_namespace => 1 )->pkg,
        'Foo::Baz::', 'is_namespace: path' );

    for my $case (@error_cases) {
        my ( $args, $expected_message ) = @$case;

        my $result = run_perlc( '--repository', $repo, @$args );

        is( $result->{exit}, 2, "@$args: usage exit" );
        like( $result->{stderr}, qr/\A\Q$expected_message\E\nUsage:/x, "@$args: names the option" );
    }
};

subtest 'new(file => ?)' => sub {
    my @cases = (

        # file          pkg           file          is_namespace basename
        [ 'Foo.pm',     'Foo',        'Foo.pm',     F(), 'Foo.pm' ],
        [ 'Foo/Bar.pm', 'Foo::Bar',   'Foo/Bar.pm', F(), 'Bar.pm' ],
        [ 'Foo',        'Foo::',      'Foo',        T(), 'Foo' ],
        [ 'Foo/Baz',    'Foo::Baz::', 'Foo/Baz',    T(), 'Baz' ],
        [ './Foo.pm',   'Foo',        'Foo.pm',     F(), 'Foo.pm' ],
        [ './Foo/Baz/', 'Foo::Baz::', 'Foo/Baz',    T(), 'Baz' ],
    );

    # A bad file is perlc's own: confesses
    my @error_cases = (
        [ 'Nope.pm',     "pkg Nope (file Nope.pm) does not match anything in $repository_path" ],
        [ 'Foo/Bar',     "pkg Foo::Bar:: (file Foo/Bar) does not match anything in $repository_path" ],
        [ '/etc/Foo.pm', "pkg ::etc::Foo (file /etc/Foo.pm) does not match anything in $repository_path" ],
    );

    plan @cases + @error_cases;

    for my $case (@cases) {
        my ( $file, @expected ) = @$case;

        is_relative_file( [ file => $file ], @expected );
    }

    for my $case (@error_cases) {
        my ( $file, $expected_message ) = @$case;

        confesses_like( [ file => $file ], $expected_message );
    }
};

subtest 'new(pkg => ?)' => sub {
    my @cases = (

        # pkg           pkg           file          is_namespace basename
        [ 'Foo',        'Foo',        'Foo.pm',     F(), 'Foo.pm' ],
        [ 'Foo::Bar',   'Foo::Bar',   'Foo/Bar.pm', F(), 'Bar.pm' ],
        [ 'Foo::',      'Foo::',      'Foo',        T(), 'Foo' ],
        [ 'Foo::Baz::', 'Foo::Baz::', 'Foo/Baz',    T(), 'Baz' ],
    );

    # A bad pkg is perlc's own: confesses
    my @error_cases = (
        [ 'Nope',       "pkg Nope (file Nope.pm) does not match anything in $repository_path" ],
        [ 'Foo::Bar::', "pkg Foo::Bar:: (file Foo/Bar) does not match anything in $repository_path" ],
        [ 'Foo-Bar',    "pkg Foo-Bar (file Foo-Bar.pm) does not match anything in $repository_path" ],
    );

    plan @cases + @error_cases;

    for my $case (@cases) {
        my ( $pkg, @expected ) = @$case;

        is_relative_file( [ pkg => $pkg ], @expected );
    }

    for my $case (@error_cases) {
        my ( $pkg, $expected_message ) = @$case;

        confesses_like( [ pkg => $pkg ], $expected_message );
    }
};

subtest 'is_valid_pkg' => sub {
    plan 2;

    ok( App::perlc::RelativeFile->new( pkg => 'Foo::Bar' )->is_valid_pkg, 'package' );
    ok( App::perlc::RelativeFile->new( pkg => 'Foo::' )->is_valid_pkg,    'namespace' );
};

# One test: RelativeFile from @$args has these, and exists
sub is_relative_file {
    my ( $args, $pkg, $file, $is_namespace, $basename ) = @_;

    is( App::perlc::RelativeFile->new(@$args),
        object {
            call pkg          => $pkg;
            call file         => $file;
            call is_namespace => $is_namespace;
            call basename     => $basename;
            call exists       => T();
        },
        "@$args",
      );

    return;
}

# One test: RelativeFile from @$args confesses $expected_message, first line only
sub confesses_like {
    my ( $args, $expected_message ) = @_;

    my $error     = dies { App::perlc::RelativeFile->new(@$args) };
    my ($message) = split /\n/, $error // '';

    my $args_name = join ' ', map { $_ // 'undef' } @$args;

    like( $message, qr/\A\Q$expected_message\E[ ]at[ ]/x, "new($args_name): confesses" );

    return;
}
