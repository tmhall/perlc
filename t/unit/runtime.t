#!/usr/bin/env perl

use strict;
use warnings;

use Test2::V0;

plan 6;

use Capture::Tiny qw(capture_stdout);
use Carp qw(confess);
use FindBin qw($Bin);
use Path::Tiny qw(path);
use lib "$Bin/../lib", "$Bin/../../lib";

use App::perlc::Plugin::Verbose;
use App::perlc::Runtime;

use Local::PerlcTest qw(make_lib_dir);

# Lib dir of plugins that print each hook they're given, as First and Second.
# Unlisted implements the hooks too, but lists none in runtime_hooks.
my $recorder_lib_dir = make_lib_dir(
    {   'Recorder/First.pm'    => recorder_plugin('First'),
        'Recorder/Second.pm'   => recorder_plugin('Second'),
        'Recorder/Unlisted.pm' => recorder_plugin( 'Unlisted', 'sub runtime_hooks { return }' ),
    }
);

subtest 'lib_path before set_lib_path' => sub {
    plan 1;

    my $error     = dies { App::perlc::Runtime->lib_path };
    my ($message) = split /\n/, $error // '';

    my $expected_message = 'App::perlc::Runtime lib_path is read before the build sets it';

    like( $message, qr/\A\Q$expected_message\E[ ]at[ ]/x, 'confesses' );
};

subtest 'set_lib_path' => sub {
    plan 2;

    App::perlc::Runtime->set_lib_path('lib');

    is( App::perlc::Runtime->lib_path, path('lib')->absolute->stringify, 'lib_path is the dir made absolute, as a string' );

    App::perlc::Runtime->set_lib_path(undef);

    ok( dies { App::perlc::Runtime->lib_path }, 'undef unsets it' );
};

subtest 'new([invalid args])' => sub {
    my @cases = (
        {   test_name        => 'an unrecognized parameter',
            args             => [ lib_dir => $recorder_lib_dir, hooks => [], plugins => [], extra => 1 ],
            expected_message => 'Unrecognized parameters: extra',
        },
        {   test_name        => 'no lib_dir',
            args             => [ hooks => [], plugins => [] ],
            expected_message => 'lib_dir is required',
        },
        {   test_name        => 'no hooks',
            args             => [ lib_dir => $recorder_lib_dir, plugins => [] ],
            expected_message => 'hooks is required',
        },
        {   test_name        => 'no plugins',
            args             => [ lib_dir => $recorder_lib_dir, hooks => [] ],
            expected_message => 'plugins is required',
        },
    );

    plan scalar @cases;

    for my $case (@cases) {
        my $test_name        = delete $case->{test_name}        // confess 'test_name is required';
        my $args             = delete $case->{args}             // confess 'args is required';
        my $expected_message = delete $case->{expected_message} // confess 'expected_message is required';

        confess "Unrecognized keys: @{[ keys %$case ]}" if keys %$case;

        my $error     = dies { App::perlc::Runtime->new(@$args) };
        my ($message) = split /\n/, $error // '';

        like( $message, qr/\A\Q$expected_message\E[ ]at[ ]/x, "$test_name: confesses" );
    }
};

subtest 'new(lib_dir => ?, hooks => ?, plugins => ?)' => sub {
    plan 3;

    my $verbose = bless { config => [] }, 'App::perlc::Plugin::Verbose';

    App::perlc::Runtime->new(
        lib_dir => $recorder_lib_dir,
        hooks   => [qw(on_runtime_setup on_runtime_namespace_start)],
        plugins => [ $verbose, bless( { config => [] }, 'Recorder::First' ) ],
    );

    is( App::perlc::Runtime->lib_path, $recorder_lib_dir->absolute->stringify, 'sets lib_path' );
    ref_is( App::perlc::Plugin::Verbose->instance, $verbose, 'each plugin becomes its class instance' );
    ok( Recorder::First->can('on_runtime_setup'), "a plugin of the lib dir loads from it" );
};

subtest 'hooks call each plugin in order' => sub {
    plan 2;

    my $runtime = App::perlc::Runtime->new(
        lib_dir => $recorder_lib_dir,
        hooks   => [qw(on_runtime_setup on_runtime_namespace_start)],
        plugins => [ bless( { config => [] }, 'Recorder::Second' ), bless( { config => [] }, 'Recorder::First' ) ],
    );

    my $setup_output     = capture_stdout { $runtime->on_runtime_setup };
    my $namespace_output = capture_stdout { $runtime->on_runtime_namespace_start('Recorder::') };

    is( $setup_output, "Second on_runtime_setup\nFirst on_runtime_setup\n", 'on_runtime_setup' );
    is( $namespace_output,
        "Second on_runtime_namespace_start Recorder::\nFirst on_runtime_namespace_start Recorder::\n",
        'on_runtime_namespace_start, given the namespace'
      );
};

subtest 'hooks call only the plugins listing them in runtime_hooks' => sub {
    plan 1;

    my $runtime = App::perlc::Runtime->new(
        lib_dir => $recorder_lib_dir,
        hooks   => [qw(on_runtime_setup on_runtime_namespace_start)],
        plugins => [ bless( { config => [] }, 'Recorder::Unlisted' ), bless( { config => [] }, 'Recorder::First' ) ],
    );

    my $setup_output = capture_stdout { $runtime->on_runtime_setup };

    is( $setup_output, "First on_runtime_setup\n", 'not the plugin leaving it out' );
};

# Plugin Recorder::$name, printing each runtime hook it's given; $extra_code
# appended to its body
sub recorder_plugin {
    my ( $name, $extra_code ) = @_;

    $extra_code //= '';

    my $plugin_code = <<"END_OF_PM";
package Recorder::$name;
use strict;
use warnings;
use parent 'App::perlc::Plugin';
sub on_runtime_setup { print "$name on_runtime_setup\\n" }
sub on_runtime_namespace_start { print "$name on_runtime_namespace_start \@{[ \$_[1]->pkg ]}\\n" }
$extra_code
1;
END_OF_PM

    return $plugin_code;
}
