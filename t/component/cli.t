#!/usr/bin/env perl

use strict;
use warnings;

use Test2::V0;

plan 9;

use Carp qw(confess);
use FindBin qw($Bin);
use lib "$Bin/../lib", "$Bin/../../lib";

use App::perlc::CLI;

subtest 'parses options and aliases' => sub {
    plan 6;

    my $cli = cli(
        qw(
            --ignore Foo:: -i Bar.pm
            --isolated-namespace QA::
            --script-id branch
            --lib /lib
            --script-only
            --warn-with-stack-trace
        )
    );

    is( $cli->ignore,             [qw(Foo:: Bar.pm)], '--ignore and -i' );
    is( $cli->isolated_namespace, ['QA::'],           '--isolated-namespace' );
    is( $cli->script_id,          'branch',           '--script-id' );
    is( $cli->lib_dir,            '/lib',             '--lib' );
    ok( $cli->script_only,           '--script-only' );
    ok( $cli->warn_with_stack_trace, '--warn-with-stack-trace' );
};

subtest 'unknown options pass through to extra_argv' => sub {
    plan 2;

    my $cli = cli(qw(--no-soap --ignore Foo::));

    is( $cli->extra_argv, ['--no-soap'], 'kept for the saved custom options' );
    is( $cli->ignore,     ['Foo::'],     'known options still parsed' );
};

subtest 'specified_savable_options' => sub {
    plan 1;

    my @names = map { $_->name } cli(qw(--ignore Foo:: --verbose --script-id x))->specified_savable_options;

    is( \@names, [qw(ignore script_id)], 'only the given savable options, by name' );
};

subtest merge_cli => sub {
    plan 4;

    my $base = App::perlc::CLI->new;
    $base->merge_cli( cli(qw(--ignore A:: --ignore B:: --script-id first)) );
    $base->merge_cli( cli(qw(--ignore B:: --ignore C:: --ignore C:: --script-id second)) );

    is( $base->ignore,    [qw(A:: B:: B:: C:: C::)], 'arrays append, repeats kept' );
    is( $base->script_id, 'second',                  'a later scalar replaces' );

    my $savable = App::perlc::CLI->new( is_savable => 1 );
    $savable->merge_cli( cli(qw(--ignore A:: --ignore B::)) );
    $savable->merge_cli( cli(qw(--ignore B:: --ignore C:: --ignore C::)) );

    is( $savable->ignore, [qw(A:: B:: C::)], 'savable arrays append, skipping values already present' );

    my $saved_with_repeat = App::perlc::CLI->FROM_HASH( { ignore => [qw(A:: B:: A::)] }, '.perlcrc', 'default_cli' );
    $saved_with_repeat->merge_cli( cli(qw(--ignore C::)) );

    is( $saved_with_repeat->ignore, [qw(A:: B:: C::)], 'a repeat already saved, as by hand, is dropped' );
};

subtest remove_cli => sub {
    plan 2;

    my $base = App::perlc::CLI->new;
    $base->merge_cli( cli(qw(--ignore A:: --ignore B:: --script-id first)) );
    $base->remove_cli( cli(qw(--ignore A:: --script-id first)) );

    is( $base->ignore, ['B::'], 'only the given array value is removed' );
    ok( !defined $base->script_id, 'the scalar is cleared' );
};

subtest 'TO_HASH and FROM_HASH round trip' => sub {
    plan 3;

    my $hash = cli( qw(--ignore A:: --env-override-json), '{"K":"v"}' )->TO_HASH;

    is( $hash,
        {   ignore            => ['A::'],
            env_override_json => ['{"K":"v"}'],
        },
        'only the given savable options',
      );

    my $loaded = App::perlc::CLI->FROM_HASH( $hash, '.perlcrc', 'default_cli' );

    ok( $loaded->is_savable, 'loaded as savable' );
    is( $loaded->TO_HASH, $hash, 'round trips' );
};

subtest format_savable => sub {
    plan 1;

    my $cli = cli( qw(--ignore A:: --ignore B:: --env-override-json), '{"K":"v"}' );

    is( $cli->format_savable, <<'END_OF_FORMAT', 'one option per line, shell quoted' );
--env-override-json '{"K":"v"}'
--ignore A::
--ignore B::
END_OF_FORMAT
};

subtest 'the help flag is pre-scanned from argv, without exiting' => sub {
    my @cases = (
        { argv => ['--help'],                            help => 1, name    => '--help' },
        { argv => ['-?'],                                help => 1, name    => '-?' },
        { argv => ['-h'],                                help => 1, name    => '-h' },
        { argv => ['--usage'],                           help => 1, name    => '--usage' },
        { argv => ['--hel'],                             help => 1, name    => 'abbreviated' },
        { argv => [qw(--lib /lib --help)],               help => 1, lib_dir => '/lib', name => 'keeping --lib' },
        { argv => [qw(--ignore A:: --help --script-id)], help => 1, name    => 'beside an option missing its value' },
        { argv => [qw(--ignore A::)],         help => 0, ignore      => ['A::'],         name => 'not given' },
        { argv => [qw(-- --help)],            help => 0, extra_argv  => [qw(-- --help)], name => 'after the -- terminator' },
        { argv => ['--description=--help'],   help => 0, description => '--help',        name => 'as an attached value' },
        { argv => [qw(--description --help)], help => 0, description => '--help',        name => 'as a separate value' },
    );

    plan scalar @cases + 1;

    for my $case (@cases) {
        my $name = delete $case->{name} // confess 'name is required';
        my $argv = delete $case->{argv} // confess 'argv is required';
        my $help = delete $case->{help} // confess 'help is required';

        # Optional: attributes expected besides the help flag
        my %expected_attributes;
        $expected_attributes{ignore}      = delete $case->{ignore}      if exists $case->{ignore};
        $expected_attributes{lib_dir}     = delete $case->{lib_dir}     if exists $case->{lib_dir};
        $expected_attributes{extra_argv}  = delete $case->{extra_argv}  if exists $case->{extra_argv};
        $expected_attributes{description} = delete $case->{description} if exists $case->{description};

        confess "Unrecognized keys: @{[ keys %$case ]}" if keys %$case;

        subtest $name => sub {
            plan 1 + keys %expected_attributes;

            my $cli = cli(@$argv);

            is( !!$cli->help_flag, !!$help, $help ? 'help_flag set' : 'help_flag not set' );

            for my $attribute ( sort keys %expected_attributes ) {
                is( $cli->$attribute, $expected_attributes{$attribute}, $attribute );
            }
        };
    }

    local @ARGV = ('--help');
    ok( App::perlc::CLI->new_with_options->help_flag, 'read from @ARGV when no argv is given' );
};

subtest 'the config subcommand takes its words before the options' => sub {
    my @cases = (
        {   test_name              => 'config alone lists',
            argv                   => [qw(config)],
            expected_config_action => 'list',
            expected_custom_option => undef,
            expected_extra_argv    => [],
        },
        {   test_name              => 'an action',
            argv                   => [qw(config add --ignore A::)],
            expected_config_action => 'add',
            expected_custom_option => undef,
            expected_extra_argv    => [],
        },
        {   test_name              => 'an action and a custom option name',
            argv                   => [qw(config delete no-soap --ignore A::)],
            expected_config_action => 'delete',
            expected_custom_option => 'no-soap',
            expected_extra_argv    => [],
        },
        {   test_name              => 'options, then list',
            argv                   => [qw(config --lib lib)],
            expected_config_action => 'list',
            expected_custom_option => undef,
            expected_extra_argv    => [],
        },
        {   test_name              => 'a name after the options is left over',
            argv                   => [qw(config add --ignore A:: no-soap)],
            expected_config_action => 'add',
            expected_custom_option => undef,
            expected_extra_argv    => ['no-soap'],
        },
        {   test_name              => 'an unknown action is taken as given',
            argv                   => [qw(config frob)],
            expected_config_action => 'frob',
            expected_custom_option => undef,
            expected_extra_argv    => [],
        },
        {   test_name              => 'config after an option is no subcommand',
            argv                   => [qw(--verbose config add)],
            expected_config_action => undef,
            expected_custom_option => undef,
            expected_extra_argv    => [qw(config add)],
        },
        {   test_name              => 'config as an option value is no subcommand',
            argv                   => [qw(--ignore config)],
            expected_config_action => undef,
            expected_custom_option => undef,
            expected_extra_argv    => [],
        },
    );

    plan 3 * @cases;

    for my $case (@cases) {
        my $test_name              = delete $case->{test_name} // confess 'test_name is required';
        my $argv                   = delete $case->{argv}      // confess 'argv is required';
        my $expected_config_action = delete $case->{expected_config_action};
        my $expected_custom_option = delete $case->{expected_custom_option};
        my $expected_extra_argv    = delete $case->{expected_extra_argv} // confess 'expected_extra_argv is required';

        confess "Unrecognized keys: @{[ keys %$case ]}" if keys %$case;

        my $cli = cli(@$argv);

        is( $cli->config_action,    $expected_config_action, "$test_name: config_action" );
        is( $cli->custom_option,    $expected_custom_option, "$test_name: custom_option" );
        is( $cli->extra_argv // [], $expected_extra_argv,    "$test_name: extra_argv" );
    }
};

# App::perlc::CLI parsed from @argv
sub cli {
    my @argv = @_;

    return App::perlc::CLI->new_with_options( argv => \@argv );
}
