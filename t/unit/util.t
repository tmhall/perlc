#!/usr/bin/env perl

use strict;
use warnings;

## no critic (RequireExtendedFormatting) the patterns match literal messages

use Test2::V0;

plan 8;

use FindBin qw($Bin);
use lib "$Bin/../lib", "$Bin/../../lib";

use App::perlc::Util qw(
    lib_dirs_sharing_namespaces
    lib_root_for_module
    namespaces_in_lib_dir
    natural_sort_cmp
    perl_file_to_pkg
    perl_pkg_to_file
    shell_quote
);

use PerlcTest qw(temp_dir);

subtest natural_sort_cmp => sub {
    plan 6;

    is( natural_sort_cmp( 'Foo2',  'Foo10' ), -1, 'numbers compare by value' );
    is( natural_sort_cmp( 'Foo10', 'Foo2' ),   1, 'and in reverse' );
    is( natural_sort_cmp( 'Foo',   'Foo' ),    0, 'equal strings' );
    is( natural_sort_cmp( 'Bar',   'Foo' ),   -1, 'plain strings compare as cmp' );

    is( [ sort { natural_sort_cmp( $a, $b ) } qw(V10 V9 V1 V100 V2) ], [qw(V1 V2 V9 V10 V100)], 'sorts a list naturally', );

    is( [ sort { natural_sort_cmp( $a, $b ) } qw(A/B10/C A/B2/C) ],
        [qw(A/B2/C A/B10/C)], 'each run of digits within a path is padded',
      );
};

subtest perl_file_to_pkg => sub {
    my @cases = (
        [ 'Foo.pm',          'Foo',            'top level package' ],
        [ 'Foo/Bar.pm',      'Foo::Bar',       'nested package' ],
        [ './Foo/Bar.pm',    'Foo::Bar',       'leading ./ is removed' ],
        [ 'Foo/Bar',         'Foo::Bar::',     'directory becomes a namespace' ],
        [ 'Foo/Bar/',        'Foo::Bar::',     'directory with a trailing slash' ],
        [ 'Foo/Bar//',       'Foo::Bar::',     'repeated trailing slashes' ],
        [ './Foo',           'Foo::',          'top level directory from find' ],
        [ '.',               '',               'the repository itself' ],
        [ './',              '',               'the repository itself with a slash' ],
        [ 'Foo/Bar/Baz2.pm', 'Foo::Bar::Baz2', 'digits in the name' ],
    );

    plan scalar @cases;

    for my $case (@cases) {
        my ( $file, $pkg, $name ) = @$case;
        is( perl_file_to_pkg($file), $pkg, "$name: $file" );
    }
};

subtest perl_pkg_to_file => sub {
    my @cases = (
        [ 'Foo',        'Foo.pm',     'top level package' ],
        [ 'Foo::Bar',   'Foo/Bar.pm', 'nested package' ],
        [ 'Foo::Bar::', 'Foo/Bar',    'namespace becomes a directory' ],
        [ 'Foo::',      'Foo',        'top level namespace' ],
    );

    plan scalar @cases;

    for my $case (@cases) {
        my ( $pkg, $file, $name ) = @$case;
        is( perl_pkg_to_file($pkg), $file, "$name: $pkg" );
    }
};

subtest 'round trips' => sub {
    my @pkgs  = qw(Foo Foo::Bar Foo::Bar::Baz Foo:: Foo::Bar::);
    my @files = qw(Foo.pm Foo/Bar.pm Foo/Bar/Baz.pm);

    plan @pkgs + @files;

    for my $pkg (@pkgs) {
        is( perl_file_to_pkg( perl_pkg_to_file($pkg) ), $pkg, "pkg -> file -> pkg: $pkg" );
    }

    for my $file (@files) {
        is( perl_pkg_to_file( perl_file_to_pkg($file) ), $file, "file -> pkg -> file: $file" );
    }
};

subtest lib_root_for_module => sub {
    my @cases = (
        [ 'lib/Foo.pm',          "package Foo;\n",                       'lib',      'top level package' ],
        [ 'lib/Foo/Bar.pm',      "package Foo::Bar;\n",                  'lib',      'nested package' ],
        [ 'perl/lib/Foo/Bar.pm', "package Foo::Bar;\n",                  'perl/lib', 'nested lib directory' ],
        [ 'Foo/Bar.pm',          "package Foo::Bar;\n",                  '.',        'the file is the package file' ],
        [ 'lib/Foo.pm',          "package Foo 1.002;\n",                 'lib',      'package with a version' ],
        [ 'lib/Foo.pm',          "package Foo {\n}\n",                   'lib',      'package block' ],
        [ 'lib/Foo.pm',          "  package Foo;\n",                     'lib',      'indented package' ],
        [ 'lib/Foo.pm',          "package Foo::Helper;\npackage Foo;\n", 'lib',      'the package matching the path' ],
        [ 'lib/Foo.pm',          "package Bar;\n",                       undef,      'no package matches the path' ],
        [ 'lib/Foo.pm',          "1;\n",                                 undef,      'no package' ],
        [ 'lib/XFoo.pm',         "package Foo;\n",                       undef,      'only whole path components match' ],
        [ 'lib/Foo.pm',          "# package Foo;\n",                     undef,      'a comment is not a package' ],
    );

    plan scalar @cases;

    for my $case (@cases) {
        my ( $file, $content, $root, $name ) = @$case;
        is( lib_root_for_module( $file, $content ), $root, "$name: $file" );
    }
};

subtest shell_quote => sub {
    plan 9;

    is( shell_quote('plain'),             'plain',             'plain word is left alone' );
    is( shell_quote('Foo::Bar'),          'Foo::Bar',          'package name is left alone' );
    is( shell_quote('./bin/x.sh'),        './bin/x.sh',        'simple path is left alone' );
    is( shell_quote('KEY=value,a+b@c%d'), 'KEY=value,a+b@c%d', 'other safe punctuation' );
    is( shell_quote('two words'),         q{'two words'},      'space is quoted' );
    is( shell_quote(''),                  q{''},               'empty string is quoted' );
    is( shell_quote(q{it's}),             q{'it'\''s'},        'single quote is escaped' );
    is( shell_quote('{"A":1}'),           q{'{"A":1}'},        'json is quoted' );
    is( shell_quote('$HOME'),             q{'$HOME'},          'dollar is quoted' );
};

# Namespaces in a lib dir; each case is its files
subtest namespaces_in_lib_dir => sub {
    my @cases = (
        {   name     => 'a top level package',
            files    => ['Foo.pm'],
            expected => ['Foo'],
        },
        {   name     => 'a directory without a package of its own, holding a single namespace, is followed down',
            files    => [ 'App/perlc.pm', 'App/perlc/CLI.pm' ],
            expected => ['App::perlc'],
        },
        {   name     => 'through every level that holds a single namespace',
            files    => [ 'Company/Team/Tool/Run.pm', 'Company/Team/Tool/Stop.pm' ],
            expected => ['Company::Team::Tool'],
        },
        {   name     => 'but not past a package of its own',
            files    => [ 'Foo.pm', 'Foo/Bar.pm' ],
            expected => ['Foo'],
        },
        {   name     => 'nor a directory holding several namespaces',
            files    => [ 'App/perlc.pm', 'App/Ack.pm' ],
            expected => ['App'],
        },
        {   name     => 'each top level namespace separately',
            files    => [ 'Foo/Thing.pm',   'Bar/Baz/Quux.pm', 'Bar/Baz/Quux/More.pm' ],
            expected => [ 'Bar::Baz::Quux', 'Foo::Thing' ],
        },
        {   name     => 'a directory without a module beneath it does not count',
            files    => [ 'App/perlc.pm', 'App/notes/todo.txt', 'auto/App/perlc/.packlist' ],
            expected => ['App::perlc'],
        },
        {   name     => 'nor one whose modules are only beneath a directory not named as a package',
            files    => [ 'App/perlc.pm', 'Foo/not-a-package/X.pm' ],
            expected => ['App::perlc'],
        },
        {   name     => 'only .pm files and directories named as packages count',
            files    => [ 'Foo.pm', 'notes.txt', '.perlcrc', 'not-a-package/X.pm', 'Bar.pm.orig' ],
            expected => ['Foo'],
        },
        {   name     => 'none in an empty directory',
            files    => [],
            expected => [],
        },

        # as_finely_as: named as finely as the namespaces given
        {   name         => 'as_finely_as: into a namespace holding one given, beside others',
            files        => [ 'App/perlc.pm', 'App/perlc/CLI.pm', 'App/Ack.pm', 'Moose.pm' ],
            as_finely_as => ['App::perlc'],
            expected     => [ 'App::Ack', 'App::perlc', 'Moose' ],
        },
        {   name         => 'as_finely_as: not past a namespace given',
            files        => [ 'Company/Team/Tool/Run.pm', 'Company/Team/Tool/Stop.pm' ],
            as_finely_as => ['Company::Team'],
            expected     => ['Company::Team'],
        },
        {   name         => 'as_finely_as: a namespace given that is not there changes nothing',
            files        => [ 'App/perlc.pm', 'App/Ack.pm' ],
            as_finely_as => ['Old::Gone'],
            expected     => ['App'],
        },
    );

    plan scalar @cases;

    for my $case (@cases) {
        my $dir = temp_dir('namespaces');

        $dir->child($_)->touchpath->spew_utf8("1;\n") for @{ $case->{files} };

        # The lib dir alone, or named along with as_finely_as
        my @args = $case->{as_finely_as} ? ( lib_dir => $dir, as_finely_as => $case->{as_finely_as} ) : ($dir);

        is( [ namespaces_in_lib_dir(@args) ], $case->{expected}, $case->{name} );
    }
};

subtest lib_dirs_sharing_namespaces => sub {
    my @cases = (
        {   name     => 'a lib dir with the same namespace is included',
            of       => ['Foo.pm'],
            among    => [ ['Foo.pm'] ],
            expected => [0],
        },
        {   name     => 'one with another namespace is left out',
            of       => ['Foo.pm'],
            among    => [ ['Bar.pm'] ],
            expected => [],
        },
        {   name     => 'one namespace in common is enough',
            of       => [ 'Foo.pm', 'Bar.pm' ],
            among    => [ [ 'Bar.pm', 'Baz.pm' ] ],
            expected => [0],
        },
        {   name     => 'namespaces match exactly, not by containing one another',
            of       => [ 'App/perlc.pm', 'App/Ack.pm' ],
            among    => [ ['App/perlc.pm'] ],
            expected => [],
        },
        {   name     => 'those sharing a namespace, in their order among the others',
            of       => ['Foo.pm'],
            among    => [ ['Foo.pm'], ['Bar.pm'], [ 'Foo.pm', 'Baz.pm' ] ],
            expected => [ 0, 2 ],
        },
        {   name     => 'none from a lib dir without modules',
            of       => [],
            among    => [ ['Foo.pm'] ],
            expected => [],
        },
        {   name     => 'none among none',
            of       => ['Foo.pm'],
            among    => [],
            expected => [],
        },
    );

    plan @cases + 2;

    for my $case (@cases) {
        my ( $of, @among ) = map { lib_dir_with(@$_) } $case->{of}, @{ $case->{among} };

        is( [ lib_dirs_sharing_namespaces( of => $of, among => \@among ) ], [ @among[ @{ $case->{expected} } ] ], $case->{name} );
    }

    like( dies { lib_dirs_sharing_namespaces( among => [] ) }, qr/\AMissing parameter: of /, 'of is required' );
    like(
        dies { lib_dirs_sharing_namespaces( of => temp_dir('of'), among => [], from => [] ) },
        qr/\AUnrecognized parameters: from /,
        'other parameters die'
    );
};

# A new lib dir holding @files, each a module
sub lib_dir_with {
    my @files = @_;

    my $dir = temp_dir('lib');

    $dir->child($_)->touchpath->spew_utf8("1;\n") for @files;

    return $dir;
}
