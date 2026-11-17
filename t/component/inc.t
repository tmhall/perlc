#!/usr/bin/env perl

use strict;
use warnings;

use Test2::V0;

use FindBin qw($Bin);
use lib "$Bin/../lib", "$Bin/../../lib";

use PerlcTest qw(new_perlc temp_dir);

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
    {   name      => 'a repository found from the cwd is kept, and not checked again',
        dirs      => [ { '.perlcrc' => "surprise: {}\n", 'App/perlc.pm' => '' } ],
        cwd_repos => [0],
        expected  => [0],
        ignored   => [],
    },
);

plan scalar @cases;

for my $case (@cases) {
    subtest $case->{name} => sub {
        plan 2;

        my @dirs = map { make_dir($_) } @{ $case->{dirs} };
        my @inc  = map {"$_"} ( @dirs, $case->{twice} ? $dirs[0]->child( 'App', '..' ) : () );

        my $perlc = new_perlc(undef);

        my @repos;
        my $warnings = warnings {
            local @INC = @inc;
            @repos = $perlc->get_inc_repos( @dirs[ @{ $case->{cwd_repos} || [] } ] );
        };

        is( [ map {"$_"} @repos ], [ map {"$dirs[$_]"} @{ $case->{expected} } ], 'the repositories found' );
        is( $warnings,
            [ map {"Ignoring @{[ $dirs[ $_->[0] ]->child('.perlcrc') ]} in \@INC, as $_->[1].\n"} @{ $case->{ignored} } ],
            'a warning for each ignored, saying why'
          );
    };
}

# A new directory holding $files, each path mapped to its content
sub make_dir {
    my $files = shift;

    my $dir = temp_dir('inc');

    $dir->child($_)->touchpath->spew_utf8( $files->{$_} ) for keys %$files;

    return $dir;
}
