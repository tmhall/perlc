#!/usr/bin/env perl

use strict;
use warnings;

use Test2::V0;

plan 1;

use Carp qw(confess);
use FindBin qw($Bin);
use Path::Tiny qw(path);
use lib "$Bin/../lib", "$Bin/../../lib";

use Local::PerlcTest qw(
    make_lib_dir
    run_perlc
);

# Lib dir: Builder, a plugin keeping what build gives it in on_build_setup and
# printing it in on_runtime_setup; App, and App::Model beneath it
my $lib_dir = make_lib_dir(
    {   'Builder.pm' => <<'END_OF_PM',
package Builder;
use strict;
use warnings;
use parent 'App::perlc::Plugin';
sub on_build_setup {
    my $self = shift;
    $self->{pkgs}     = join ' ', sort map { $_->pkg } $self->build->relative_files;
    $self->{lib_path} = $self->build->lib_path;
    return;
}
sub on_runtime_setup {
    my $self = shift;
    print "$self->{pkgs}\n$self->{lib_path}\n";
    return;
}
1;
END_OF_PM
        'App.pm'       => "package App;\nuse strict;\nuse warnings;\n1;\n",
        'App/Model.pm' => "package App::Model;\nuse strict;\nuse warnings;\n1;\n",
    }
);

subtest 'build, from on_build_setup to the runtime' => sub {
    my @cases = (
        {   test_name     => 'every package',
            options       => [ '--plugin' => 'Builder' ],
            expected_pkgs => 'App App::Model Builder',
        },
        {   test_name     => 'a package ignored',
            options       => [ '--plugin' => 'Builder', '--ignore' => 'App::Model' ],
            expected_pkgs => 'App Builder',
        },
    );

    plan 3 * @cases;

    for my $case (@cases) {
        my $test_name     = delete $case->{test_name}     // confess 'test_name is required';
        my $options       = delete $case->{options}       // confess 'options is required';
        my $expected_pkgs = delete $case->{expected_pkgs} // confess 'expected_pkgs is required';

        confess "Unrecognized keys: @{[ keys %$case ]}" if keys %$case;

        my $result = run_perlc( '--lib', $lib_dir, @$options );

        is( $result->{exit}, 0, "$test_name: passes" ) or diag $result->{stderr};

        my ( $pkgs, $lib_path ) = split /\n/, $result->{stdout};

        is( $pkgs, $expected_pkgs, "$test_name: relative_files, those on_build_filter kept, reach the runtime" );
        is( path( $lib_path // '' )->realpath->stringify,
            path($lib_dir)->realpath->stringify,
            "$test_name: lib_path is the lib dir"
          );
    }
};
