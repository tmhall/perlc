#!/usr/bin/env perl

use strict;
use warnings;

## no critic (RequireExtendedFormatting) the pattern matches a literal message

use Test2::V0;

use Config;
use FindBin qw($Bin);
use lib "$Bin/../lib", "$Bin/../../lib";

use App::perlc::Perlcrc;
use PerlcTest qw(has_git make_git_repo new_perlc run_perlc_in temp_dir);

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

plan @cases + 2;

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
    plan 3;

    my $dir = temp_dir('cwd');
    $dir->child( 'lib', '.perlcrc' )->touchpath;

    my $lib = $dir->child('lib')->realpath;

    my @others = map { make_dir( { '.perlcrc' => "namespaces:\n  - $_\n", "$_.pm" => '' } )->realpath } qw(Other Another);

    my $result = do {
        local $ENV{PERL5LIB} = "$others[0]";
        run_perlc_in( $dir, '--config-list' );
    };
    like( $result->{stderr}, inc_note( 'the cwd', $lib, [ $others[0] ] ), 'given when @INC does not hold the repository' );

    $result = do {
        local $ENV{PERL5LIB} = join $Config{path_sep}, @others;
        run_perlc_in( $dir, '--config-list' );
    };
    like( $result->{stderr}, inc_note( 'the cwd', $lib, \@others ), 'listing each repository @INC holds, one per line' );

    $result = do {
        local $ENV{PERL5LIB} = join $Config{path_sep}, $others[0], $lib;
        run_perlc_in( $dir, '--config-list' );
    };
    is( $result->{stderr}, '', 'not when it does, and it is not warned about as an @INC repository either' );
};

# Found from git's modules, the note says so, and how to save it, in place of
# a separate notice.
subtest 'the note that @INC is linked elsewhere, for a repository found from git' => sub {
    skip_all 'git is not available' if !has_git();

    plan 1;

    my $repo  = make_git_repo( { 'lib/Foo.pm' => "package Foo;\n1;\n" } )->realpath;
    my $other = make_dir( { '.perlcrc' => "namespaces:\n  - Other\n", 'Other.pm' => '' } )->realpath;

    my $result = do {
        local $ENV{PERL5LIB} = "$other";
        run_perlc_in( $repo, '--config-list' );
    };

    my $lib = $repo->child('lib');

    like(
        $result->{stderr},
        inc_note(
            "the modules in the git repository at $repo",
            $lib, [$other], "Run perlc --repository $lib --config-add to save it.\n"
        ),
        'one notice, saying how it was found and how to save it'
    );
};

# The whole note for the repository $lib, found from $found_from, with the
# @INC repositories $inc_repos aligned under it, and then $to_save if any.
# Run from a checkout, perlc's own lib is in @INC first, and is listed too
# when it has a .perlcrc.
sub inc_note {
    my ( $found_from, $lib, $inc_repos, $to_save ) = @_;

    my $indent = ' ' x 11;

    my $note = quotemeta "Using the lib directory found from $found_from, not one in \@INC:\n    cwd:   $lib\n    \@INC:  ";

    my $inc_lines = join "\n$indent", map {quotemeta} @$inc_repos;

    $to_save = quotemeta( $to_save // '' );

    return qr/\A$note(?:.+\n$indent)?$inc_lines\n$to_save\n\z/;
}

# A new directory holding $files, each path mapped to its content
sub make_dir {
    my $files = shift;

    my $dir = temp_dir('inc');

    $dir->child($_)->touchpath->spew_utf8( $files->{$_} ) for keys %$files;

    return $dir;
}
