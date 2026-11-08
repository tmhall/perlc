#!/usr/bin/env perl

use strict;
use warnings;

use Test2::V0;

plan 7;

use FindBin qw($Bin);
use lib "$Bin/../lib", "$Bin/../../lib";

use MyCompileCheck::CLI;

sub cli {
    my @argv = @_;

    return MyCompileCheck::CLI->new_with_options( argv => \@argv );
}

subtest 'parses options and aliases' => sub {
    plan 5;

    my $cli = cli( qw(--ignore Foo:: -i Bar.pm --defer QA:: --name branch --test-script --dir), '/repo' );

    is( $cli->ignore,             [qw(Foo:: Bar.pm)], '--ignore and -i' );
    is( $cli->isolated_namespace, ['QA::'],           '--defer' );
    is( $cli->name,               'branch',           '--name' );
    is( $cli->repository,         '/repo',            '--dir' );
    ok( $cli->test_script, '--test-script' );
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

    my $base = MyCompileCheck::CLI->new;
    $base->merge_cli( cli(qw(--ignore A:: --ignore B:: --name first)) );
    $base->merge_cli( cli(qw(--ignore B:: --ignore C:: --name second)) );

    is( $base->ignore, [qw(A:: B:: C::)], 'arrays append, skipping values already present' );
    is( $base->name,   'second',          'a later scalar replaces' );
};

subtest remove_cli => sub {
    plan 2;

    my $base = MyCompileCheck::CLI->new;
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

    my $loaded = MyCompileCheck::CLI->FROM_HASH( $hash, '.perlcrc', 'default' );

    ok( $loaded->is_savable, 'loaded as savable' );
    is( $loaded->TO_HASH, $hash, 'round trips' );
};

subtest format_savable => sub {
    plan 1;

    my $cli = cli( qw(--ignore A:: --ignore B:: --env-override-json), '{"K":"v"}' );

    is( $cli->format_savable, <<'EoFORMAT', 'one option per line, shell quoted' );
--env-override-json '{"K":"v"}'
--ignore A::
--ignore B::
EoFORMAT
};
