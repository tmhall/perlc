#!/usr/bin/env perl

use strict;
use warnings;

## no critic (RequireExtendedFormatting) the patterns match literal messages

use Test2::V0;

plan 8;

use Carp qw(confess);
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

use Local::PerlcTest qw(temp_dir);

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
        {   test_name    => 'top level package',
            file         => 'Foo.pm',
            expected_pkg => 'Foo',
        },
        {   test_name    => 'nested package',
            file         => 'Foo/Bar.pm',
            expected_pkg => 'Foo::Bar',
        },
        {   test_name    => 'leading ./ is removed',
            file         => './Foo/Bar.pm',
            expected_pkg => 'Foo::Bar',
        },
        {   test_name    => 'directory becomes a namespace',
            file         => 'Foo/Bar',
            expected_pkg => 'Foo::Bar::',
        },
        {   test_name    => 'directory with a trailing slash',
            file         => 'Foo/Bar/',
            expected_pkg => 'Foo::Bar::',
        },
        {   test_name    => 'repeated trailing slashes',
            file         => 'Foo/Bar//',
            expected_pkg => 'Foo::Bar::',
        },
        {   test_name    => 'top level directory from find',
            file         => './Foo',
            expected_pkg => 'Foo::',
        },
        {   test_name    => 'the lib directory itself',
            file         => '.',
            expected_pkg => '',
        },
        {   test_name    => 'the lib directory itself with a slash',
            file         => './',
            expected_pkg => '',
        },
        {   test_name    => 'digits in the name',
            file         => 'Foo/Bar/Baz2.pm',
            expected_pkg => 'Foo::Bar::Baz2',
        },
    );

    plan scalar @cases;

    for my $case (@cases) {
        my $test_name    = delete $case->{test_name}    // confess 'test_name is required';
        my $file         = delete $case->{file}         // confess 'file is required';
        my $expected_pkg = delete $case->{expected_pkg} // confess 'expected_pkg is required';

        confess "Unrecognized keys: @{[ keys %$case ]}" if keys %$case;

        is( perl_file_to_pkg($file), $expected_pkg, "$test_name: $file" );
    }
};

subtest perl_pkg_to_file => sub {
    my @cases = (
        {   test_name     => 'top level package',
            pkg           => 'Foo',
            expected_file => 'Foo.pm',
        },
        {   test_name     => 'nested package',
            pkg           => 'Foo::Bar',
            expected_file => 'Foo/Bar.pm',
        },
        {   test_name     => 'namespace becomes a directory',
            pkg           => 'Foo::Bar::',
            expected_file => 'Foo/Bar',
        },
        {   test_name     => 'top level namespace',
            pkg           => 'Foo::',
            expected_file => 'Foo',
        },
    );

    plan scalar @cases;

    for my $case (@cases) {
        my $test_name     = delete $case->{test_name}     // confess 'test_name is required';
        my $pkg           = delete $case->{pkg}           // confess 'pkg is required';
        my $expected_file = delete $case->{expected_file} // confess 'expected_file is required';

        confess "Unrecognized keys: @{[ keys %$case ]}" if keys %$case;

        is( perl_pkg_to_file($pkg), $expected_file, "$test_name: $pkg" );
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
        {   test_name     => 'top level package',
            file          => 'lib/Foo.pm',
            content       => "package Foo;\n",
            expected_root => 'lib',
        },
        {   test_name     => 'nested package',
            file          => 'lib/Foo/Bar.pm',
            content       => "package Foo::Bar;\n",
            expected_root => 'lib',
        },
        {   test_name     => 'nested lib directory',
            file          => 'perl/lib/Foo/Bar.pm',
            content       => "package Foo::Bar;\n",
            expected_root => 'perl/lib',
        },
        {   test_name     => 'the file is the package file',
            file          => 'Foo/Bar.pm',
            content       => "package Foo::Bar;\n",
            expected_root => '.',
        },
        {   test_name     => 'package with a version',
            file          => 'lib/Foo.pm',
            content       => "package Foo 1.002;\n",
            expected_root => 'lib',
        },
        {   test_name     => 'package block',
            file          => 'lib/Foo.pm',
            content       => "package Foo {\n}\n",
            expected_root => 'lib',
        },
        {   test_name     => 'indented package',
            file          => 'lib/Foo.pm',
            content       => "  package Foo;\n",
            expected_root => 'lib',
        },
        {   test_name     => 'the package matching the path',
            file          => 'lib/Foo.pm',
            content       => "package Foo::Helper;\npackage Foo;\n",
            expected_root => 'lib',
        },
        {   test_name     => 'no package matches the path',
            file          => 'lib/Foo.pm',
            content       => "package Bar;\n",
            expected_root => undef,
        },
        {   test_name     => 'no package',
            file          => 'lib/Foo.pm',
            content       => "1;\n",
            expected_root => undef,
        },
        {   test_name     => 'only whole path components match',
            file          => 'lib/XFoo.pm',
            content       => "package Foo;\n",
            expected_root => undef,
        },
        {   test_name     => 'a comment is not a package',
            file          => 'lib/Foo.pm',
            content       => "# package Foo;\n",
            expected_root => undef,
        },
    );

    plan scalar @cases;

    for my $case (@cases) {
        my $test_name = delete $case->{test_name} // confess 'test_name is required';
        my $file      = delete $case->{file}      // confess 'file is required';
        my $content   = delete $case->{content}   // confess 'content is required';

        confess 'expected_root is required' if !exists $case->{expected_root};    # undef: no root
        my $expected_root = delete $case->{expected_root};

        confess "Unrecognized keys: @{[ keys %$case ]}" if keys %$case;

        is( lib_root_for_module( $file, $content ), $expected_root, "$test_name: $file" );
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
        my $name         = delete $case->{name}     // confess 'name is required';
        my $files        = delete $case->{files}    // confess 'files is required';
        my $expected     = delete $case->{expected} // confess 'expected is required';
        my $as_finely_as = delete $case->{as_finely_as};

        confess "Unrecognized keys: @{[ keys %$case ]}" if keys %$case;

        my $dir = lib_dir_with(@$files);

        # The lib dir alone, or named along with as_finely_as
        my @args = $as_finely_as ? ( lib_dir => $dir, as_finely_as => $as_finely_as ) : ($dir);

        is( [ namespaces_in_lib_dir(@args) ], $expected, $name );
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
        my $name        = delete $case->{name}     // confess 'name is required';
        my $of_files    = delete $case->{of}       // confess 'of is required';
        my $among_files = delete $case->{among}    // confess 'among is required';
        my $expected    = delete $case->{expected} // confess 'expected is required';

        confess "Unrecognized keys: @{[ keys %$case ]}" if keys %$case;

        my ( $of, @among ) = map { lib_dir_with(@$_) } $of_files, @$among_files;

        is( [ lib_dirs_sharing_namespaces( of => $of, among => \@among ) ], [ @among[@$expected] ], $name );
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

    for my $file (@files) {
        $dir->child($file)->touchpath->spew_utf8("1;\n");
    }

    return $dir;
}
