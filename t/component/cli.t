#!/usr/bin/env perl

use strict;
use warnings;

use Test2::V0;

plan 8;

use FindBin qw($Bin);
use lib "$Bin/../lib", "$Bin/../../lib";

use App::perlc::CLI;

sub cli {
    my @argv = @_;

    return App::perlc::CLI->new_with_options( argv => \@argv );
}

subtest 'parses options and aliases' => sub {
    plan 6;

    my $cli = cli( qw(--ignore Foo:: -i Bar.pm --defer QA:: --name branch --test-script -w --dir), '/repo' );

    is( $cli->ignore,             [qw(Foo:: Bar.pm)], '--ignore and -i' );
    is( $cli->isolated_namespace, ['QA::'],           '--defer' );
    is( $cli->name,               'branch',           '--name' );
    is( $cli->repository,         '/repo',            '--dir' );
    ok( $cli->test_script,           '--test-script' );
    ok( $cli->warn_with_stack_trace, '-w' );
};

subtest 'unknown options pass through to extra_argv' => sub {
    plan 2;

    my $cli = cli(qw(--no-soap --ignore Foo::));

    is( $cli->extra_argv, ['--no-soap'], 'kept for the saved config options' );
    is( $cli->ignore,     ['Foo::'],     'known options still parsed' );
};

subtest 'specified_savable_attributes' => sub {
    plan 1;

    my @names = map { $_->name } cli(qw(--ignore Foo:: --verbose --name x))->specified_savable_attributes;

    is( \@names, [qw(ignore name)], 'only the given savable options, by name' );
};

subtest merge_cli => sub {
    plan 2;

    my $base = App::perlc::CLI->new;
    $base->merge_cli( cli(qw(--ignore A:: --ignore B:: --name first)) );
    $base->merge_cli( cli(qw(--ignore B:: --ignore C:: --name second)) );

    is( $base->ignore, [qw(A:: B:: C::)], 'arrays append, skipping values already present' );
    is( $base->name,   'second',          'a later scalar replaces' );
};

subtest remove_cli => sub {
    plan 2;

    my $base = App::perlc::CLI->new;
    $base->merge_cli( cli(qw(--ignore A:: --ignore B:: --name first)) );
    $base->remove_cli( cli(qw(--ignore A:: --name first)) );

    is( $base->ignore, ['B::'], 'only the given array value is removed' );
    ok( !defined $base->name, 'the scalar is cleared' );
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

subtest 'the help flag is taken from argv, without exiting' => sub {
    my @cases = (
        { argv => ['--help'],                         help => 1, name    => '--help' },
        { argv => ['-?'],                             help => 1, name    => '-?' },
        { argv => ['-h'],                             help => 1, name    => '-h' },
        { argv => ['--usage'],                        help => 1, name    => '--usage' },
        { argv => [qw(--ignore A:: --help --name x)], help => 1, ignore  => ['A::'],          name => 'alongside other options' },
        { argv => [qw(--ignore A::)],                 help => 0, ignore  => ['A::'],          name => 'not given' },
        { argv => [qw(-- --help)],                 help => 0, extra_argv => [qw(-- --help)],  name => 'after the -- terminator' },
        { argv => ['--config-description=--help'], help => 0, config_description => '--help', name => 'as an attached value' },
    );

    plan scalar @cases + 1;

    for my $case (@cases) {
        subtest $case->{name} => sub {
            my @checks = grep { exists $case->{$_} } qw(ignore extra_argv config_description);

            plan 1 + @checks;

            my $cli = cli( @{ $case->{argv} } );

            is( !!$cli->help_flag, !!$case->{help}, $case->{help} ? 'help_flag set' : 'help_flag not set' );
            is( $cli->$_,          $case->{$_},     $_ ) for @checks;
        };
    }

    local @ARGV = ('--help');
    ok( App::perlc::CLI->new_with_options->help_flag, 'read from @ARGV when no argv is given' );
};
