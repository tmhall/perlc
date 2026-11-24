#!/usr/bin/env perl

use strict;
use warnings;

use Test2::V0;

plan 10;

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

    is( pkgs_to_compile_check($perlc), [qw(A B Z2 Z10 Legacy::Old QA::Helper)], 'Z2 before Z10, packages before subdirs' );
};

subtest Ignore => sub {
    plan 1;

    my $perlc = new_perlc($lib_dir);

    for my $ignored (qw(B Legacy::)) {
        $perlc->process_plugin( 'App::perlc::Plugin::Ignore', $ignored );
    }

    is( pkgs_to_compile_check($perlc), [qw(A Z2 Z10 QA::Helper)], 'package, and everything beneath namespace, left out' );
};

subtest IsolatedNamespace => sub {
    plan 5;

    my $perlc = new_perlc($lib_dir);
    $perlc->process_plugin( 'App::perlc::Plugin::IsolatedNamespace', 'Legacy' );

    is( pkgs_to_compile_check($perlc), [qw(A B Z2 Z10 QA::Helper Legacy::Old)], 'isolated namespace after the others' );

    $perlc = new_perlc($lib_dir);
    $perlc->process_plugin( 'App::perlc::Plugin::IsolatedNamespace', 'QA' );

    is( pkgs_to_compile_check($perlc), [qw(A B Z2 Z10 Legacy::Old QA::Helper)], 'isolated namespace sorts last' );

    my $plugin = $perlc->instance_for_plugin->{'App::perlc::Plugin::IsolatedNamespace'};
    my $qa     = App::perlc::RelativeFile->new( pkg => 'QA::' );

    ok( lives { $plugin->on_runtime_namespace_start($qa) }, 'nothing loaded yet' );

    local $INC{'QA/Helper.pm'}    = 'loaded early';
    local $INC{'QA/Sub/Thing.pm'} = 'loaded early';

    my $loaded_error = dies { $plugin->on_runtime_namespace_start($qa) };

    my $expected_error
        = "--isolated-namespace QA:: was incorrectly loaded by other code.\n"
        . "Only code in QA:: may use it.  Loaded:\n"
        . "    QA::Helper\n"
        . "    QA::Sub::Thing\n"
        . "Rerun with --isolated-namespace-require to see the code that used it.\n";

    is( $loaded_error, $expected_error, 'loaded by other code is an error, listing each package, suggesting the option' );

    $plugin->require_override(1);

    my $loaded_with_require_error = dies { $plugin->on_runtime_namespace_start($qa) };

    my $expected_with_require_error
        = "--isolated-namespace QA:: was incorrectly loaded by other code.\n"
        . "Only code in QA:: may use it.  Loaded:\n"
        . "    QA::Helper\n"
        . "    QA::Sub::Thing\n";

    is( $loaded_with_require_error, $expected_with_require_error, 'with --isolated-namespace-require, no suggestion' );
};

subtest 'Ignore and IsolatedNamespace together' => sub {
    plan 1;

    my $perlc = new_perlc($lib_dir);
    $perlc->process_plugin( 'App::perlc::Plugin::IsolatedNamespace', 'QA::' );
    $perlc->process_plugin( 'App::perlc::Plugin::Ignore',            'A' );

    is( pkgs_to_compile_check($perlc), [qw(B Z2 Z10 Legacy::Old QA::Helper)], 'filtered, then sorted' );
};

subtest 'on_build_filter' => sub {
    plan 2;

    my $perlc = new_perlc($lib_dir);

    push @{ $perlc->plugins }, map { Local::TestPlugin->new( filtered_out_pkg => $_ ) } qw(B QA::Helper);

    is( pkgs_to_compile_check($perlc), [qw(A Z2 Z10 Legacy::Old)], 'a package is kept if every plugin keeps it' );

    push @{ $perlc->plugins }, map { Local::TestPlugin->new( filtered_out_pkg => $_ ) } qw(A Z2 Z10 Legacy::Old);

    is( pkgs_to_compile_check($perlc), [], 'none kept' );
};

subtest 'isolated namespaces deep in the tree' => sub {
    my $deep_lib_dir = make_lib_dir(
        {   'A/B/Base.pm'   => "package A::B::Base;\n1;\n",
            'A/B/QA/S/T.pm' => "package A::B::QA::S::T;\n1;\n",
            'A/B/QA/T.pm'   => "package A::B::QA::T;\n1;\n",
            'A/B/QA/Z/T.pm' => "package A::B::QA::Z::T;\n1;\n",
            'A/C/Other.pm'  => "package A::C::Other;\n1;\n",
            'D/E/F/Base.pm' => "package D::E::F::Base;\n1;\n",
            'D/E/F/QA/T.pm' => "package D::E::F::QA::T;\n1;\n",
        }
    );

    my @cases = (
        {   test_name        => 'none',
            isolated         => [],
            expected_ordered => [
                'A::B::Base',  'A::B::QA::T',   'A::B::QA::S::T', 'A::B::QA::Z::T',
                'A::C::Other', 'D::E::F::Base', 'D::E::F::QA::T',
            ],
        },
        {   test_name        => 'after namespaces higher up',
            isolated         => ['A::B::QA'],
            expected_ordered => [
                'A::B::Base',  'A::C::Other',    'D::E::F::Base', 'D::E::F::QA::T',
                'A::B::QA::T', 'A::B::QA::S::T', 'A::B::QA::Z::T',
            ],
        },
        {   test_name        => 'two, both after everything outside',
            isolated         => [ 'A::B::QA', 'D::E::F::QA' ],
            expected_ordered => [
                'A::B::Base',     'A::C::Other',    'D::E::F::Base', 'A::B::QA::T',
                'A::B::QA::S::T', 'A::B::QA::Z::T', 'D::E::F::QA::T',
            ],
        },
        {   test_name        => 'one inside another, after the rest of that one',
            isolated         => [ 'A::B::QA', 'A::B::QA::S' ],
            expected_ordered => [
                'A::B::Base',  'A::C::Other',    'D::E::F::Base', 'D::E::F::QA::T',
                'A::B::QA::T', 'A::B::QA::Z::T', 'A::B::QA::S::T',
            ],
        },
        {   test_name        => 'and with one given twice, as when saved and on the command line',
            isolated         => [ 'A::B::QA', 'A::B::QA/', 'A::B::QA::S' ],
            expected_ordered => [
                'A::B::Base',  'A::C::Other',    'D::E::F::Base', 'D::E::F::QA::T',
                'A::B::QA::T', 'A::B::QA::Z::T', 'A::B::QA::S::T',
            ],
        },
    );

    plan scalar @cases;

    for my $case (@cases) {
        my $test_name        = delete $case->{test_name}        // confess 'test_name is required';
        my $isolated         = delete $case->{isolated}         // confess 'isolated is required';
        my $expected_ordered = delete $case->{expected_ordered} // confess 'expected_ordered is required';

        confess "Unrecognized keys: @{[ keys %$case ]}" if keys %$case;

        my $perlc = new_perlc($deep_lib_dir);

        for my $isolated_namespace (@$isolated) {
            $perlc->process_plugin( 'App::perlc::Plugin::IsolatedNamespace', $isolated_namespace );
        }

        is( pkgs_to_compile_check($perlc), $expected_ordered, $test_name );
    }
};

subtest 'on_build_sort with the default build_sort_priority' => sub {
    my @cases = (
        {   test_name        => 'one plugin decides, natural sort after',
            first_pkgs       => [qw(Z10)],
            expected_ordered => [qw(Z10 A B Z2 Legacy::Old QA::Helper)],
        },
        {   test_name        => 'same priority: first added asked first',
            first_pkgs       => [qw(Z10 B)],
            expected_ordered => [qw(Z10 B A Z2 Legacy::Old QA::Helper)],
        },
        {   test_name        => 'ahead of packages in other dirs',
            first_pkgs       => [qw(QA::Helper)],
            expected_ordered => [qw(QA::Helper A B Z2 Z10 Legacy::Old)],
        },
        {   test_name        => 'same priority, added the other way',
            first_pkgs       => [qw(B Z10)],
            expected_ordered => [qw(B Z10 A Z2 Legacy::Old QA::Helper)],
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
            push @{ $perlc->plugins }, Local::TestPlugin->new( first_pkg => $first_pkg );
        }

        is( pkgs_to_compile_check($perlc), $expected_ordered, $test_name );
    }
};

subtest 'IsolatedNamespace ahead of the default build_sort_priority' => sub {
    plan 1;

    my $perlc = new_perlc($lib_dir);

    push @{ $perlc->plugins }, Local::TestPlugin->new( first_pkg => 'QA::Helper' );
    $perlc->process_plugin( 'App::perlc::Plugin::IsolatedNamespace', 'QA' );

    is( pkgs_to_compile_check($perlc), [qw(A B Z2 Z10 Legacy::Old QA::Helper)], 'isolated namespace still sorts last' );
};

subtest 'on_build_sort_setup' => sub {
    my @cases = (
        {   test_name        => 'sorts from what it saw of every package',
            filtered_out     => [],
            expected_ordered => [qw(Legacy::Old QA::Helper A B Z2 Z10)],
        },
        {   test_name        => 'sees only the packages kept by on_build_filter',
            filtered_out     => [qw(A B Z2)],
            expected_ordered => [qw(Z10 Legacy::Old QA::Helper)],
        },
    );

    plan scalar @cases;

    for my $case (@cases) {
        my $test_name        = delete $case->{test_name}        // confess 'test_name is required';
        my $filtered_out     = delete $case->{filtered_out}     // confess 'filtered_out is required';
        my $expected_ordered = delete $case->{expected_ordered} // confess 'expected_ordered is required';

        confess "Unrecognized keys: @{[ keys %$case ]}" if keys %$case;

        my $perlc = new_perlc($lib_dir);

        for my $filtered_out_pkg (@$filtered_out) {
            push @{ $perlc->plugins }, Local::TestPlugin->new( filtered_out_pkg => $filtered_out_pkg );
        }

        push @{ $perlc->plugins }, Local::FewestInDirFirstPlugin->new;

        is( pkgs_to_compile_check($perlc), $expected_ordered, $test_name );
    }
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

# pkgs $perlc compile checks, in order
sub pkgs_to_compile_check {
    my ($perlc) = @_;

    my @pkgs_to_compile_check = map { $_->pkg } $perlc->packages_to_compile_check;

    return \@pkgs_to_compile_check;
}

# Plugin sorting first_pkg first and leaving out filtered_out_pkg, each optional
package Local::TestPlugin;

use Carp qw(confess);

use parent -norequire, 'App::perlc::Plugin';

sub new {
    my ( $class, %args ) = @_;

    my $first_pkg        = delete $args{first_pkg}        // '';
    my $filtered_out_pkg = delete $args{filtered_out_pkg} // '';

    confess "Unrecognized parameters: @{[ keys %args ]}" if keys %args;

    my $plugin = $class->SUPER::new;

    $plugin->{first_pkg}        = $first_pkg;
    $plugin->{filtered_out_pkg} = $filtered_out_pkg;

    return $plugin;
}

sub on_build_filter {
    my ( $self, $relative_file ) = @_;

    my $is_kept = $relative_file->pkg ne $self->{filtered_out_pkg};

    return $is_kept;
}

sub on_build_sort {
    my ( $self, $relative_file_a, $relative_file_b ) = @_;

    my $first_pkg = $self->{first_pkg};

    my $first_pkg_cmp = ( $relative_file_b->pkg eq $first_pkg ) <=> ( $relative_file_a->pkg eq $first_pkg );

    return $first_pkg_cmp;
}

# Plugin sorting packages in dirs with the fewest packages first, counted in
# on_build_sort_setup
package Local::FewestInDirFirstPlugin;    ## no critic (ProhibitMultiplePackages) second test plugin, beside the first

use parent -norequire, 'App::perlc::Plugin';

sub on_build_sort_setup {
    my ( $self, @relative_files ) = @_;

    my %pkg_count_for_dir;

    for my $relative_file (@relative_files) {
        $pkg_count_for_dir{ $relative_file->dirname }++;
    }

    $self->{pkg_count_for_dir} = \%pkg_count_for_dir;

    return;
}

sub on_build_sort {
    my ( $self, $relative_file_a, $relative_file_b ) = @_;

    my $pkg_count_for_dir = $self->{pkg_count_for_dir};

    my $fewest_in_dir_cmp
        = $pkg_count_for_dir->{ $relative_file_a->dirname } <=> $pkg_count_for_dir->{ $relative_file_b->dirname };

    return $fewest_in_dir_cmp;
}
