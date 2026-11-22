#!/usr/bin/env perl

use strict;
use warnings;

use Test2::V0;

plan 7;

use Carp qw(confess);
use FindBin qw($Bin);
use lib "$Bin/../lib", "$Bin/../../lib";

use Local::PerlcTest qw(make_lib_dir new_perlc);

use App::perlc::RelativeFile;

my $lib_dir = make_lib_dir(
    {   'A.pm'          => "package A;\n1;\n",
        'B.pm'          => "package B;\n1;\n",
        'QA/Helper.pm'  => "package QA::Helper;\n1;\n",
        'Z10.pm'        => "package Z10;\n1;\n",
        'Z2.pm'         => "package Z2;\n1;\n",
        'Legacy/Old.pm' => "package Legacy::Old;\n1;\n",
    }
);

subtest 'no plugins: natural sort' => sub {
    plan 1;

    my $perlc = new_perlc($lib_dir);

    is( ordered( $perlc, top_level() ), [qw(A B Legacy:: QA:: Z2 Z10)], 'Z2 before Z10' );
};

subtest Ignore => sub {
    plan 1;

    my $perlc = new_perlc($lib_dir);

    for my $ignored (qw(B Legacy::)) {
        $perlc->process_plugin( 'App::perlc::Plugin::Ignore', $ignored );
    }

    is( ordered( $perlc, top_level() ), [qw(A QA:: Z2 Z10)], 'package and namespace left out' );
};

subtest IsolatedNamespace => sub {
    plan 3;

    my $perlc = new_perlc($lib_dir);
    $perlc->process_plugin( 'App::perlc::Plugin::IsolatedNamespace', 'QA' );

    is( ordered( $perlc, top_level() ), [qw(A B Legacy:: Z2 Z10 QA::)], 'isolated namespace sorts last' );

    my $plugin = $perlc->instance_for_plugin->{'App::perlc::Plugin::IsolatedNamespace'};
    my $qa     = App::perlc::RelativeFile->new( pkg => 'QA::' );

    ok( lives { $plugin->on_namespace_start($qa) }, 'nothing loaded yet' );

    local $INC{'QA/Helper.pm'}    = 'loaded early';
    local $INC{'QA/Sub/Thing.pm'} = 'loaded early';

    my $loaded_error = dies { $plugin->on_namespace_start($qa) };

    my $expected_error
        = "--isolated-namespace QA:: was incorrectly loaded by other code.\n"
        . "Only code in QA:: may use it.  Loaded:\n"
        . "    QA::Helper\n"
        . "    QA::Sub::Thing\n";

    is( $loaded_error, $expected_error, 'loaded by other code is an error, listing each package' );
};

subtest 'Ignore and IsolatedNamespace together' => sub {
    plan 1;

    my $perlc = new_perlc($lib_dir);
    $perlc->process_plugin( 'App::perlc::Plugin::IsolatedNamespace', 'QA::' );
    $perlc->process_plugin( 'App::perlc::Plugin::Ignore',            'A' );

    is( ordered( $perlc, top_level() ), [qw(B Legacy:: Z2 Z10 QA::)], 'filtered, then sorted' );
};

subtest 'on_sort with the default sort_priority' => sub {
    my @cases = (
        {   test_name        => 'one plugin decides, natural sort after',
            first_pkgs       => [qw(Z10)],
            expected_ordered => [qw(Z10 A B Legacy:: QA:: Z2)],
        },
        {   test_name        => 'same priority: first added asked first',
            first_pkgs       => [qw(Z10 B)],
            expected_ordered => [qw(Z10 B A Legacy:: QA:: Z2)],
        },
        {   test_name        => 'same priority, added the other way',
            first_pkgs       => [qw(B Z10)],
            expected_ordered => [qw(B Z10 A Legacy:: QA:: Z2)],
        },
    );

    plan scalar @cases;

    for my $case (@cases) {
        my $test_name        = delete $case->{test_name}        // confess 'test_name is required';
        my $first_pkgs       = delete $case->{first_pkgs}       // confess 'first_pkgs is required';
        my $expected_ordered = delete $case->{expected_ordered} // confess 'expected_ordered is required';

        confess "Unrecognized keys: @{[ keys %$case ]}" if keys %$case;

        my $perlc = new_perlc($lib_dir);

        for my $first_pkg (@$first_pkgs) {
            push @{ $perlc->plugins }, Local::SortFirst->new($first_pkg);
        }

        is( ordered( $perlc, top_level() ), $expected_ordered, $test_name );
    }
};

subtest 'IsolatedNamespace ahead of the default sort_priority' => sub {
    plan 1;

    my $perlc = new_perlc($lib_dir);

    push @{ $perlc->plugins }, Local::SortFirst->new('QA::');
    $perlc->process_plugin( 'App::perlc::Plugin::IsolatedNamespace', 'QA' );

    is( ordered( $perlc, top_level() ), [qw(A B Legacy:: Z2 Z10 QA::)], 'isolated namespace still sorts last' );
};

subtest 'process_plugin reuses the instance' => sub {
    plan 3;

    my $perlc = new_perlc($lib_dir);

    my $first = $perlc->process_plugin( 'App::perlc::Plugin::Ignore', 'A' );
    my $again = $perlc->process_plugin( 'App::perlc::Plugin::Ignore', 'B' );

    ref_is( $first, $again, 'same singleton' );
    is( $first->config,              [qw(A B)], 'config accumulates' );
    is( scalar @{ $perlc->plugins }, 1,         'added once' );
};

# Lib dir's top-level entries, as LibEntry->find gives them to on_filter
sub top_level {
    my @top_level = map { App::perlc::RelativeFile->new( file => $_ ) } qw(A.pm B.pm Legacy QA Z10.pm Z2.pm);

    return @top_level;
}

# pkg of each of @relative_files that $perlc's plugins keep, in their order
sub ordered {
    my ( $perlc, @relative_files ) = @_;

    my @ordered_pkgs = map { $_->pkg } sort { $perlc->on_sort( $a, $b ) } $perlc->on_filter(@relative_files);

    return \@ordered_pkgs;
}

# Plugin implementing only on_sort: its pkg first
package Local::SortFirst;

use parent -norequire, 'App::perlc::Plugin';

sub new {
    my ( $class, $first_pkg ) = @_;

    my $plugin = $class->SUPER::new;

    $plugin->{first_pkg} = $first_pkg;

    return $plugin;
}

sub on_sort {
    my ( $self, $relative_file_a, $relative_file_b ) = @_;

    my $first_pkg = $self->{first_pkg};

    my $first_pkg_cmp = ( $relative_file_b->pkg eq $first_pkg ) <=> ( $relative_file_a->pkg eq $first_pkg );

    return $first_pkg_cmp;
}
