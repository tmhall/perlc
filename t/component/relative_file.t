#!/usr/bin/env perl

use strict;
use warnings;

use Test2::V0;

plan 3;

use FindBin qw($Bin);
use lib "$Bin/../lib", "$Bin/../../lib";

use PerlcTest qw(new_perlc make_repo);

use MyCompileCheck::RelativeFile;

my $repo = make_repo(
    {   'Foo.pm'         => "package Foo;\n1;\n",
        'Foo/Bar.pm'     => "package Foo::Bar;\n1;\n",
        'Foo/Baz/Qux.pm' => "package Foo::Baz::Qux;\n1;\n",
    }
);

new_perlc($repo);

sub relative_file {
    my ( $value, %args ) = @_;

    return MyCompileCheck::RelativeFile->new( option => '--test', value => $value, %args );
}

subtest 'packages and paths' => sub {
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

    plan scalar @cases;

    for my $case (@cases) {
        my ( $value, $pkg, $file, $is_namespace, $basename ) = @$case;

        is( relative_file($value),
            object {
                call pkg          => $pkg;
                call file         => $file;
                call is_namespace => $is_namespace;
                call basename     => $basename;
                call exists       => T();
            },
            $value,
          );
    }
};

subtest 'is_namespace makes a package a namespace' => sub {
    plan 2;

    is( relative_file( 'Foo::Baz', is_namespace => 1 )->pkg, 'Foo::Baz::', 'package' );
    is( relative_file( 'Foo/Baz',  is_namespace => 1 )->pkg, 'Foo::Baz::', 'path' );
};

subtest 'is_valid_pkg' => sub {
    plan 2;

    ok( relative_file('Foo::Bar')->is_valid_pkg, 'package' );
    ok( relative_file('Foo::')->is_valid_pkg,    'namespace' );
};
