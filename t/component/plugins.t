#!/usr/bin/env perl

use strict;
use warnings;

use Test2::V0;

plan 6;

use FindBin qw($Bin);
use lib "$Bin/../lib", "$Bin/../../lib";

use PerlcTest qw(new_perlc make_repo);

use MyCompileCheck::RelativeFile;

my $repo = make_repo(
    {   'A.pm'          => "package A;\n1;\n",
        'B.pm'          => "package B;\n1;\n",
        'QA/Helper.pm'  => "package QA::Helper;\n1;\n",
        'Z10.pm'        => "package Z10;\n1;\n",
        'Z2.pm'         => "package Z2;\n1;\n",
        'Legacy/Old.pm' => "package Legacy::Old;\n1;\n",
    }
);

# The top level entries of the repository, as File::Find gives them to on_filter
sub top_level {
    return map { MyCompileCheck::RelativeFile->new( option => 'find', value => "./$_" ) } qw(A.pm B.pm Legacy QA Z10.pm Z2.pm);
}

sub ordered {
    my ( $perlc, @relative_files ) = @_;

    return [ map { $_->pkg } sort { $perlc->on_sort( $a, $b ) } $perlc->on_filter(@relative_files) ];
}

subtest 'no plugins: natural sort' => sub {
    plan 1;

    my $perlc = new_perlc($repo);

    is( ordered( $perlc, top_level() ), [qw(A B Legacy:: QA:: Z2 Z10)], 'Z2 before Z10' );
};

subtest Ignore => sub {
    plan 1;

    my $perlc = new_perlc($repo);
    $perlc->process_plugin( 'MyCompileCheck::Plugin::Ignore', $_ ) for qw(B Legacy::);

    is( ordered( $perlc, top_level() ), [qw(A QA:: Z2 Z10)], 'package and namespace left out' );
};

subtest IsolatedNamespace => sub {
    plan 3;

    my $perlc = new_perlc($repo);
    $perlc->process_plugin( 'MyCompileCheck::Plugin::IsolatedNamespace', 'QA' );

    is( ordered( $perlc, top_level() ), [qw(A B Legacy:: Z2 Z10 QA::)], 'isolated namespace sorts last' );

    my $plugin = $perlc->instance_for_plugin->{'MyCompileCheck::Plugin::IsolatedNamespace'};
    my $qa     = MyCompileCheck::RelativeFile->new( option => 'namespace', value => 'QA::' );

    ok( lives { $plugin->on_namespace_start($qa) }, 'nothing loaded yet' );

    local $INC{'QA/Helper.pm'} = 'loaded early';

    like(
        dies { $plugin->on_namespace_start($qa) },
        qr/--isolated-namespace QA:: was already loaded by other code: QA\/Helper\.pm/,
        'already loaded is an error',
    );
};

subtest 'Ignore and IsolatedNamespace together' => sub {
    plan 1;

    my $perlc = new_perlc($repo);
    $perlc->process_plugin( 'MyCompileCheck::Plugin::IsolatedNamespace', 'QA::' );
    $perlc->process_plugin( 'MyCompileCheck::Plugin::Ignore',            'A' );

    is( ordered( $perlc, top_level() ), [qw(B Legacy:: Z2 Z10 QA::)], 'filtered, then sorted' );
};

subtest 'on_sort without sort_priority' => sub {
    plan 1;

    my $perlc = new_perlc($repo);

    push @{ $perlc->plugins }, mock_plugin();

    like( dies { $perlc->sort_plugins }, qr/implements on_sort but not sort_priority/, 'is an error' );
};

subtest 'process_plugin reuses the instance' => sub {
    plan 3;

    my $perlc = new_perlc($repo);

    my $first  = $perlc->process_plugin( 'MyCompileCheck::Plugin::Ignore', 'A' );
    my $second = $perlc->process_plugin( 'MyCompileCheck::Plugin::Ignore', 'B' );

    ref_is( $first, $second, 'same singleton' );
    is( $first->config,              [qw(A B)], 'config accumulates' );
    is( scalar @{ $perlc->plugins }, 1,         'added once' );
};

# A plugin that implements on_sort without sort_priority
sub mock_plugin {
    return mock {} => ( add => [ on_sort => sub {0} ] );
}
