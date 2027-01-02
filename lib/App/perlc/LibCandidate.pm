package App::perlc::LibCandidate;

use strict;
use warnings;

use Carp qw(confess);

use App::perlc::Git;
use App::perlc::LibCandidate::SourceRules;
use App::perlc::OO;
use App::perlc::Path;
use App::perlc::Perlcrc;
use App::perlc::UsageError;

# A dir that may be the lib dir to check, until App::perlc::LibPathFinder chooses one.
# Knows whether it has a .perlcrc: in it, or in its parent, naming it.  Only reads what
# is there.  A bad .perlcrc is a usage error: badly formed, another user's, for another
# dir or one that is gone, or one of two.

# ------------------------------------------------------------------------------
# Class methods

# True if a search up from $dir goes on to its parent, where a .perlcrc for $dir may be too
sub is_parent_searched {
    my ( $class, $given_dir ) = @_;

    my $dir = $given_dir->absolute;

    return 0 if $dir->is_rootdir;
    return 0 if App::perlc::Git->is_root($dir);
    return 0 if $dir->is_home_dir;                    # For Windows, where every owner is the same
    return 0 if $dir->parent->owner != $dir->owner;

    return 1;
}

# ------------------------------------------------------------------------------
# Fields

# As given or found, for messages
has dir => ( required => 1 );

# What led to it:
#
#     cli    --lib names it as the lib dir
#     cwd    searched from the cwd, so only a guess: a dir above it, a child of one, or
#            one holding modules of the git repo
#     inc    in @INC, so a dir of packages
has source => ( required => 1 );

# What the source allows
has source_rules => (
    default => sub {
        my $self = shift;

        return App::perlc::LibCandidate::SourceRules->for_source( $self->source );
    },
);

# Where the search started, if the source is cwd
has cwd => ();

# Root of the git repo whose modules led to it; none if found another way
has git_root => ();

# Its .perlcrc, loaded; undef if none
has perlcrc => (
    default => sub {
        my $self = shift;

        my $perlcrc_in_dir    = $self->_perlcrc_in_dir;
        my $perlcrc_in_parent = $self->_perlcrc_in_parent;

        if ( !$self->source_rules->allows_perlcrc_for_child ) {
            if ($perlcrc_in_dir) {
                $self->_validate_perlcrc_not_for_child($perlcrc_in_dir);
            }
        }

        # The parent's may be for a dir beside this one
        my @perlcrcs_for_dir = grep { $_->lib_path->is_same_as( $self->dir ) }
            grep {defined} $perlcrc_in_parent, $perlcrc_in_dir;

        return if !@perlcrcs_for_dir;

        # Not checked sooner, as a dir without a .perlcrc may be anyone's
        if ( !$self->source_rules->allows_other_dir_owner ) {
            my $dir = $self->dir;
            my $cwd = $self->cwd;

            if ( $dir->owner != $cwd->owner ) {
                App::perlc::UsageError->throw(
                    "$dir has a different owner than the cwd, $cwd.\nChoose the lib directory with --lib");
            }
        }

        if ( @perlcrcs_for_dir > 1 ) {
            App::perlc::UsageError->throw( "More than one .perlcrc for the lib directory @{[ $perlcrc_in_parent->lib_path ]}:\n"
                    . "    @{[ $perlcrc_in_parent->path ]}\n"
                    . "    @{[ $perlcrc_in_dir->path ]}\n"
                    . 'Delete one of them' );
        }

        my ($perlcrc) = @perlcrcs_for_dir;

        if ( $self->source_rules->requires_current_namespaces ) {
            $self->_validate_namespaces($perlcrc);
        }

        return $perlcrc;
    },
);

# The .perlcrc in the dir, loaded, whichever dir it is for; undef if none
has _perlcrc_in_dir => (
    default => sub {
        my $self = shift;

        my $perlcrc = App::perlc::Perlcrc->new( dir => $self->dir );

        return if !$perlcrc->path->exists;

        if ( !$self->source_rules->allows_other_owner_of_perlcrc_in_dir ) {
            $self->_validate_perlcrc_owner($perlcrc);
        }

        $perlcrc->load;

        return $perlcrc;
    },
);

# The .perlcrc in the parent, loaded, whichever dir it is for; undef if none
has _perlcrc_in_parent => (
    default => sub {
        my $self = shift;

        my $perlcrc = App::perlc::Perlcrc->new( dir => $self->dir->absolute->parent );

        # First, as most dirs have none, and some can't be entered, as /lost+found
        return if !$perlcrc->path->exists;
        return if !__PACKAGE__->is_parent_searched( $self->dir );

        $self->_validate_perlcrc_owner($perlcrc);

        $perlcrc->load;

        return $perlcrc;
    },
);

# ------------------------------------------------------------------------------
# Instance methods

# The child that the .perlcrc in this dir names, as a candidate; undef if none
sub candidate_for_child_named_in_perlcrc {
    my $self = shift;

    my $perlcrc = $self->_perlcrc_in_dir;

    return if !$perlcrc || $perlcrc->is_in_lib_dir;

    my $child_dir = $perlcrc->lib_path;

    # As when it is a git root: the search from it would stop there
    if ( !__PACKAGE__->is_parent_searched($child_dir) ) {
        App::perlc::UsageError->throw(
            "@{[ $perlcrc->path ]} is for the lib directory @{[ $perlcrc->lib_dir ]}, but perlc never searches above that.\n"
                . "Delete it, and run perlc config add --lib $child_dir" );
    }

    my $child_dir_candidate = __PACKAGE__->new(
        dir    => $child_dir,
        source => $self->source,
        cwd    => $self->cwd,
    );

    # Validates it too, as when it also has its own
    if ( !$child_dir_candidate->perlcrc ) {
        confess "@{[ $perlcrc->path ]} names $child_dir, which did not find it";
    }

    return $child_dir_candidate;
}

# Dies with a usage error if $perlcrc, the one in this dir, is for a child, when --lib or
# @INC says that this dir is the one holding packages
sub _validate_perlcrc_not_for_child {
    my ( $self, $perlcrc ) = @_;

    return if $perlcrc->is_in_lib_dir;

    my $dir      = $self->dir;
    my $path     = $perlcrc->path;
    my $lib_path = $perlcrc->lib_path;

    my %error_for_source = (
        cli => "The --lib $dir is not the lib directory that $path is for.\n"
            . "Give --lib $lib_path, or delete the file if it is wrong",
        inc => "\@INC has $dir, but $path is for $lib_path.\n"
            . "Put $lib_path in \@INC instead, or delete the file if it is wrong",
    );

    my $error = $error_for_source{ $self->source }
        or confess "Unrecognized source: @{[ $self->source ]}";

    App::perlc::UsageError->throw($error);
}

# Dies with a usage error if $perlcrc, in this dir or its parent, is another user's, as it
# can run commands.  Goes by the owner of the cwd, or of the dir that --lib or @INC names,
# not the user running perlc, who may be checking what root or a deploy user owns (#634).
sub _validate_perlcrc_owner {
    my ( $self, $perlcrc ) = @_;

    my %trusted_dir_for_source = (
        cli => $self->dir,
        cwd => $self->cwd,
        inc => $self->dir,
    );

    my $trusted_dir = $trusted_dir_for_source{ $self->source }
        or confess "Unrecognized source: @{[ $self->source ]}";

    my $path = $perlcrc->path;

    if ( $path->owner != $trusted_dir->owner ) {
        my %error_for_source = (
            cli => "$path has a different owner than --lib $trusted_dir",
            cwd => "$path has a different owner than the cwd, $trusted_dir.\nChoose the lib directory with --lib",
            inc => "$path has a different owner than $trusted_dir",
        );

        App::perlc::UsageError->throw( $error_for_source{ $self->source } );
    }

    return;
}

# Dies with a usage error if $perlcrc saves other namespaces than are in this dir
sub _validate_namespaces {
    my ( $self, $perlcrc ) = @_;

    if ( my $difference = $perlcrc->namespace_difference ) {
        my $dir = $self->dir;

        App::perlc::UsageError->throw( "@{[ $perlcrc->path ]} is out of date, as $difference.\n"
                . "If it was installed by mistake with other modules, delete it.\n"
                . "If perlc should check $dir, run perlc config add --lib $dir to update it." );
    }

    return;
}

1;
