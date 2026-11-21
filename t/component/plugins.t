#!/usr/bin/env perl

use strict;
use warnings;

use Test2::V0;

plan 6;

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

subtest 'on_sort without sort_priority' => sub {
    plan 1;

    my $perlc = new_perlc($lib_dir);

    push @{ $perlc->plugins }, mock_plugin();

    like( dies { $perlc->sort_plugins }, qr/implements on_sort but not sort_priority/, 'is an error' );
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

# Plugin implementing on_sort without sort_priority
sub mock_plugin {
    return mock {} => ( add => [ on_sort => sub {0} ] );
}
