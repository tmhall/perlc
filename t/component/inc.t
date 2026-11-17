#!/usr/bin/env perl

use strict;
use warnings;

## no critic (RequireExtendedFormatting) the pattern matches a literal message

use Test2::V0;

use Config;
use FindBin qw($Bin);
use lib "$Bin/../lib", "$Bin/../../lib";

use App::perlc::Perlcrc;
use PerlcTest qw(new_perlc run_perlc_in temp_dir);

# Finding the repository from @INC, where a .perlcrc is only used when it is
# well formed and saves the namespaces observed in its directory.  Each case
# is a set of directories, as they would be in @INC, given as the files in
# each.  @INC is localized to them.

my $SAVES_APP_PERLC = "namespaces:\n  - App::perlc\n";

my @cases = (
    {   name     => 'a .perlcrc saving the namespaces observed is used',
        dirs     => [ { '.perlcrc' => $SAVES_APP_PERLC, 'App/perlc.pm' => '' } ],
        expected => [0],
        ignored  => [],
    },
    {   name     => 'a directory without a .perlcrc is passed over',
        dirs     => [ { 'App/perlc.pm' => '' } ],
        expected => [],
        ignored  => [],
    },
    {   name     => 'a .perlcrc saving no namespaces is ignored',
        dirs     => [ { '.perlcrc' => '', 'App/perlc.pm' => '' } ],
        expected => [],
        ignored  => [ [ 0, 'it saves no namespaces' ] ],
    },
    {   name     => 'a badly formed .perlcrc is ignored',
        dirs     => [ { '.perlcrc' => "surprise: {}\n", 'App/perlc.pm' => '' } ],
        expected => [],
        ignored  => [ [ 0, 'it has unknown fields: surprise' ] ],
    },
    {   name     => 'a .perlcrc in a shared directory is ignored',
        dirs     => [ { '.perlcrc' => $SAVES_APP_PERLC, 'App/perlc.pm' => '', 'Moose.pm' => '', 'Try/Tiny.pm' => '' } ],
        expected => [],
        ignored  => [ [ 0, 'it does not save the namespaces: Moose, Try::Tiny' ] ],
    },
    {   name     => 'a .perlcrc saving a namespace no longer there is ignored',
        dirs     => [ { '.perlcrc' => "${SAVES_APP_PERLC}  - Old::Gone\n", 'App/perlc.pm' => '' } ],
        expected => [],
        ignored  => [ [ 0, 'it saves namespaces not there: Old::Gone' ] ],
    },
    {   name     => 'only the .perlcrc saving the namespaces observed is used',
        dirs     => [ { '.perlcrc' => '', 'Other.pm' => '' }, { '.perlcrc' => $SAVES_APP_PERLC, 'App/perlc.pm' => '' } ],
        expected => [1],
        ignored  => [ [ 0, 'it saves no namespaces' ] ],
    },
    {   name     => 'a directory in @INC twice is found once',
        dirs     => [ { '.perlcrc' => $SAVES_APP_PERLC, 'App/perlc.pm' => '' } ],
        twice    => 1,
        expected => [0],
        ignored  => [],
    },
    {   name      => 'a repository found from the cwd is left out, and not checked',
        dirs      => [ { '.perlcrc' => "surprise: {}\n", 'App/perlc.pm' => '' } ],
        cwd_repos => [0],
        expected  => [],
        ignored   => [],
    },
);

plan @cases + 1;

# Older Perls, such as 5.14, load parts of themselves from @INC on first use,
# as utf8_heavy.pl for slurp_utf8.  Run once with the real @INC, as each case
# replaces it.  Warnings then are about this machine's @INC, so are dropped.
{
    local $SIG{__WARN__} = sub { };

    my $dir = make_dir( { '.perlcrc' => $SAVES_APP_PERLC, 'App/perlc.pm' => '' } );

    local @INC = ( @INC, "$dir" );
    new_perlc(undef)->get_inc_repos( cwd_repos => [$dir] );
}

for my $case (@cases) {
    subtest $case->{name} => sub {
        plan 2;

        my @dirs = map { make_dir($_) } @{ $case->{dirs} };
        my @inc  = map {"$_"} ( @dirs, $case->{twice} ? $dirs[0]->child( 'App', '..' ) : () );

        my $perlc = new_perlc(undef);

        my @repos;
        my $warnings = warnings {
            local @INC = @inc;
            @repos = $perlc->get_inc_repos( cwd_repos => [ @dirs[ @{ $case->{cwd_repos} || [] } ] ] );
        };

        is( [ map {"$_"} @repos ], [ map {"$dirs[$_]"} @{ $case->{expected} } ], 'the repositories found' );
        is( $warnings,
            [ map {"Ignoring @{[ $dirs[ $_->[0] ]->child('.perlcrc') ]} in \@INC, as $_->[1].\n"} @{ $case->{ignored} } ],
            'a warning for each ignored, saying why'
          );
    };
}

# A repository found from the cwd gets a note when @INC holds other
# repositories but not this one.  perlc runs in its own process, so another
# repository is put in its @INC through PERL5LIB.
subtest 'the note that @INC is linked elsewhere' => sub {
    plan 2;

    my $dir = temp_dir('cwd');
    $dir->child( 'lib', '.perlcrc' )->touchpath;

    my $lib = $dir->child('lib')->realpath;

    my $other = make_dir( { '.perlcrc' => "namespaces:\n  - Other\n", 'Other.pm' => '' } );

    my $result = do {
        local $ENV{PERL5LIB} = "$other";
        run_perlc_in( $dir, '--config-list' );
    };
    like( $result->{stderr}, qr/^ +Note: \@INC is linked elsewhere\./m, 'given when @INC does not hold the repository' );

    $result = do {
        local $ENV{PERL5LIB} = join $Config{path_sep}, $other, $lib;
        run_perlc_in( $dir, '--config-list' );
    };
    is( $result->{stderr}, '', 'not when it does, and it is not warned about as an @INC repository either' );
};

# A new directory holding $files, each path mapped to its content
sub make_dir {
    my $files = shift;

    my $dir = temp_dir('inc');

    $dir->child($_)->touchpath->spew_utf8( $files->{$_} ) for keys %$files;

    return $dir;
}
