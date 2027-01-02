package App::perlc::LibPathFinder;

use strict;
use warnings;

BEGIN {
    our @EXPORT_OK = (    ## no critic (ProhibitQuotedWordLists) qw can't hold comments
        'find_lib_dir',
        'search_cwd',     # exported for tests
        'search_inc',     # exported for tests
    );
}

use Carp qw(confess);
use Exporter qw(import);

use App::perlc::Git;    # after import: may load this module back
use App::perlc::LibCandidate;
use App::perlc::LibEntry;
use App::perlc::Path qw(path);
use App::perlc::UsageError;
use App::perlc::Util qw(
    any
);

# Finds the lib dir to compile check: from --lib, else up from the cwd, else in @INC.
# Each search collects App::perlc::LibCandidates, and there must be only one

# Returns the lib dir's path, as given or found, for messages, and its
# App::perlc::Perlcrc, undef if it has none.  Dies with a usage error when there is no
# one lib dir, or a .perlcrc is bad.  lib_dir is --lib's value, undef when not given.
# is_config_add: running perlc config add, so not told to run it.
sub find_lib_dir {
    my %args = @_;

    my $cli_lib_dir   = delete $args{lib_dir};
    my $is_config_add = delete $args{is_config_add};

    confess "Unrecognized parameters: @{[ keys %args ]}" if keys %args;

    my $lib_candidate;

    if ( defined $cli_lib_dir ) {
        $lib_candidate = _candidate_for_cli_lib($cli_lib_dir);

    } else {
        my @cwd_candidates = search_cwd();
        my @inc_candidates = search_inc( skip => [ map { $_->dir } @cwd_candidates ] );

        if (@cwd_candidates) {
            $lib_candidate = _choose_from_cwd(@cwd_candidates);

            _warn_about_cwd_lib_dir(
                lib_candidate  => $lib_candidate,
                inc_candidates => \@inc_candidates,
                is_config_add  => $is_config_add,
            );

        } elsif (@inc_candidates) {
            $lib_candidate = _choose_from_inc(@inc_candidates);

            warn "Using the lib directory @{[ $lib_candidate->dir ]} from \@INC, as none was found from the cwd.\n\n";

        } else {
            App::perlc::UsageError->throw(
                "Found no lib directory from the cwd or in \@INC.\n"    #
                    . 'Choose one with --lib'
            );
        }
    }

    return ( $lib_candidate->dir, $lib_candidate->perlcrc );
}

# ------------------------------------------------------------------------------
# Collecting candidates

sub _candidate_for_cli_lib {
    my $cli_lib_dir = shift;

    my $dir = path($cli_lib_dir);

    if ( !$dir->exists ) {
        App::perlc::UsageError->throw("The --lib $dir does not exist");
    }

    if ( !$dir->is_dir ) {
        App::perlc::UsageError->throw("The --lib $dir is not a directory");
    }

    # If dir ends in . or .., use its real path: a .perlcrc in the parent saves its name
    if ( $dir->basename =~ /\A\.\.?\z/ ) {
        $dir = $dir->realpath;
    }

    return App::perlc::LibCandidate->new( dir => $dir, source => 'cli' );
}

# Walk up from the cwd, to the first dir that has a .perlcrc, names a child in one, or has
# children with their own.  Else, at a git root, where the walk stops, from its modules.
sub search_cwd {
    my $cwd = shift || App::perlc::Path->cwd;    # Given only by tests

    # Can't tell whose the cwd is, as below a dir this user can't enter
    return if $cwd->owner == -1;

    my $dir_to_search = $cwd;

    while (1) {
        my $candidate = App::perlc::LibCandidate->new(
            dir    => $dir_to_search,
            source => 'cwd',
            cwd    => $cwd,
        );

        if ( $candidate->perlcrc ) {
            return $candidate;
        }

        if ( my $child_dir_candidate = $candidate->candidate_for_child_named_in_perlcrc ) {
            return $child_dir_candidate;
        }

        # Unreadable dir, as / under Termux, holds no lib dir: walk on (#475)
        my @children = eval { $dir_to_search->children };

        # One for a grandchild is another project's, as in a dir of checkouts
        my @child_candidates = grep { $_->perlcrc } map {    #
            App::perlc::LibCandidate->new(
                dir    => $_,
                source => 'cwd',
                cwd    => $cwd,
            )
        } sort @children;

        if (@child_candidates) {
            return @child_candidates;
        }

        if ( App::perlc::Git->is_root($dir_to_search) ) {
            return _search_git_modules( $dir_to_search, $cwd );
        }

        if ( !App::perlc::LibCandidate->is_parent_searched($dir_to_search) ) {
            last;
        }

        $dir_to_search = $dir_to_search->parent;
    }

    return;
}

# Lib dirs of a git repo's modules: those with a .perlcrc, at any depth, else the one
# holding most, else all
sub _search_git_modules {
    my ( $git_root, $cwd ) = @_;

    my $git = App::perlc::Git->new( root => $git_root );

    my @candidates = map {    #
        App::perlc::LibCandidate->new(
            dir      => $_,
            source   => 'cwd',
            cwd      => $cwd,
            git_root => $git_root,
        )
    } $git->lib_dirs_of_tracked_modules;

    if ( !@candidates ) {
        App::perlc::UsageError->throw( "Found no lib directory from the modules in the git repository at $git_root.\n"
                . 'Choose the lib directory with --lib' );
    }

    if ( my @saved_candidates = grep { $_->perlcrc } @candidates ) {
        return @saved_candidates;
    }

    if ( my $main_lib_dir = $git->lib_dir_of_most_tracked_modules ) {
        return grep { $_->dir eq $main_lib_dir } @candidates;
    }

    return @candidates;
}

# Dirs in @INC with a .perlcrc saving the namespaces there.  One with a bad .perlcrc is
# reported and left out, as it may have nothing to do with the code being checked.  Each
# dir once, and none in skip.
sub search_inc {
    my %args = @_;

    my $skip = delete $args{skip} || [];

    confess "Unrecognized parameters: @{[ keys %args ]}" if keys %args;

    my %is_seen = map { $_->realpath => 1 } @$skip;

    my @candidates;

    for my $dir ( map { path($_) } grep { !ref } @INC ) {
        next if $dir eq '.';                    # search_cwd already searched it
        next if !$dir->is_dir;                  # @INC may list missing dirs
        next if $is_seen{ $dir->realpath }++;

        my $candidate = App::perlc::LibCandidate->new( dir => $dir, source => 'inc' );

        my $perlcrc;

        my $is_usable = eval {
            $perlcrc = $candidate->perlcrc;
            1;
        };

        if ( !$is_usable ) {
            my $usage_error = App::perlc::UsageError->caught($@) or die $@;

            warn "Ignoring the .perlcrc for $dir in \@INC:\n$usage_error\n\n";

        } elsif ($perlcrc) {
            push @candidates, $candidate;
        }
    }

    return @candidates;
}

# ------------------------------------------------------------------------------
# Choosing one

sub _choose_from_cwd {
    my @candidates = @_;

    return $candidates[0] if @candidates == 1;

    # All have a .perlcrc, or none
    if ( $candidates[0]->perlcrc ) {
        App::perlc::UsageError->throw( "Found several lib directories with a .perlcrc from the cwd:\n"
                . _format_dirs(@candidates)
                . 'Choose one with --lib' );
    } elsif ( my $git_root = $candidates[0]->git_root ) {
        App::perlc::UsageError->throw( "No lib directory holds most of the modules in the git repository at $git_root:\n"
                . _format_dirs(@candidates)
                . 'Choose one with --lib, and save it with perlc config add' );
    } else {
        confess "Found several lib directories, none with a .perlcrc, outside a git repository:\n" . _format_dirs(@candidates);
    }
}

sub _choose_from_inc {
    my @candidates = @_;

    return $candidates[0] if @candidates == 1;

    App::perlc::UsageError->throw( "Found several lib directories with a .perlcrc in \@INC, as none was found from the cwd:\n"
            . _format_dirs(@candidates)
            . 'Choose one with --lib' );
}

# One per line, indented
sub _format_dirs {
    my @candidates = @_;

    my $dir_list = join '', map {"    @{[ $_->dir ]}\n"} @candidates;

    return $dir_list;
}

# Warns when @INC holds a copy of the lib dir, or when it should be saved
sub _warn_about_cwd_lib_dir {
    my %args = @_;

    my $lib_candidate  = delete $args{lib_candidate}  or confess 'lib_candidate is required';
    my $inc_candidates = delete $args{inc_candidates} or confess 'inc_candidates is required';
    my $is_config_add  = delete $args{is_config_add};

    confess "Unrecognized parameters: @{[ keys %args ]}" if keys %args;

    my $dir      = $lib_candidate->dir;
    my $git_root = $lib_candidate->git_root;

    # Where anyone expects it, so no notice, nor need to save it
    my $is_lib_at_git_root = $git_root && $dir eq $git_root->child('lib');

    my $is_worth_saving = !$lib_candidate->perlcrc && !$is_config_add && !$is_lib_at_git_root;

    my $is_in_inc = any { -d && path($_)->is_same_as($dir) } grep { !ref } @INC;

    # Likely copies of this one: their modules may load in place of any missing here
    my @inc_dirs_sharing_namespaces
        = $is_in_inc
        ? ()
        : App::perlc::LibEntry->new( lib_dir => $dir )
        ->lib_dirs_sharing_namespaces( among => [ map { $_->dir } @$inc_candidates ] );

    # One notice for both; paths lined up so where clones differ stands out
    my $found_from = $git_root        ? "the modules in the git repository at $git_root" : 'the cwd';
    my $to_save    = $is_worth_saving ? "To save it, run:\n    perlc config add\n"       : '';

    if (@inc_dirs_sharing_namespaces) {
        my $inc_dir_list = join "\n           ", @inc_dirs_sharing_namespaces;

        warn "Using the lib directory found from $found_from, not the copy in \@INC:\n"
            . "    cwd:   $dir\n"
            . "    \@INC:  $inc_dir_list\n"
            . "A module missing from the cwd's copy may load from the one in \@INC.\n"
            . "$to_save\n";

    } elsif ($is_worth_saving) {
        # Relative, as the repository's path follows; the root itself in full
        my $dir_in_repo = $dir eq $git_root ? $dir : $dir->relative($git_root);

        warn "Using the lib directory $dir_in_repo, found from $found_from.\n$to_save\n";
    }

    return;
}

1;
