package App::perlc::LibPathFinder;

use strict;
use warnings;

BEGIN {
    our @EXPORT_OK = (    ## no critic (ProhibitQuotedWordLists) qw can't hold comments
        'find_perlcrc',
        'find_where_to_save_perlcrc',
        'get_inc_perlcrcs',    # exported for tests
        'search_cwd',          # exported for tests
    );
}

use Carp qw(confess);
use Exporter qw(import);

use App::perlc::Git;    # after import: may load this module back
use App::perlc::LibEntry;
use App::perlc::Path qw(path);
use App::perlc::Perlcrc;
use App::perlc::UsageError;
use App::perlc::Util qw(
    any
);

# Finds the lib dir to compile check: from --lib, else up from the cwd, else in @INC
#
# Its .perlcrc is in it or in its parent, naming it, so the file is loaded to learn its
# lib dir.  Only one per lib dir: see _confirm_only_perlcrc

# Returns the lib dir's App::perlc::Perlcrc, loaded, empty if none is saved.  Its
# lib_path is as given or found, for messages.  Dies with a usage error when there is no
# lib dir, or its .perlcrc is badly formed.  lib_dir is --lib's value, undef when not
# given.  is_config_add: running perlc config add, so not told to run it.
sub find_perlcrc {
    my %args = @_;

    my $cli_lib_dir   = delete $args{lib_dir};
    my $is_config_add = delete $args{is_config_add};

    confess "Unrecognized parameters: @{[ keys %args ]}" if keys %args;

    if ( defined $cli_lib_dir ) {
        return _find_perlcrc_for_cli_lib( lib_dir => $cli_lib_dir, is_config_add => $is_config_add );
    }

    my ( $cwd_git_root, @cwd_perlcrcs ) = search_cwd();
    my @inc_perlcrcs = get_inc_perlcrcs( cwd_perlcrcs => \@cwd_perlcrcs );

    my $error_finding_lib_dir;

    # One branch per way lib dir is found, in order of preference
    if ( @cwd_perlcrcs > 1 ) {    ## no critic (ProhibitCascadingIfElse)
        my $cwd_lib_dir_list = join '', map {"    @{[ $_->lib_path ]}\n"} @cwd_perlcrcs;

        # All have a .perlcrc, or none
        if ( $cwd_perlcrcs[0]->is_saved ) {
            $error_finding_lib_dir                                                   #
                = "Found several lib directories with a .perlcrc from the cwd:\n"    #
                . $cwd_lib_dir_list                                                  #
                . 'Choose one with --lib';
        } elsif ($cwd_git_root) {
            $error_finding_lib_dir
                = "No lib directory holds most of the modules in the git repository at $cwd_git_root:\n"
                . $cwd_lib_dir_list
                . 'Choose one with --lib, and save it with perlc config add';
        } else {
            confess "Found several lib directories, none with a .perlcrc, outside a git repository:\n$cwd_lib_dir_list";
        }

    } elsif ( @cwd_perlcrcs == 1 ) {
        return _find_perlcrc_for_single_cwd_lib_dir(
            cwd_perlcrc   => $cwd_perlcrcs[0],
            cwd_git_root  => $cwd_git_root,
            inc_perlcrcs  => \@inc_perlcrcs,
            is_config_add => $is_config_add,
        );

    } elsif ($cwd_git_root) {
        # @INC not searched: cwd is in a git repo, other than any there
        $error_finding_lib_dir
            = "Found no lib directory from the modules in the git repository at $cwd_git_root.\n"
            . 'Choose the lib directory with --lib';

    } elsif ( @inc_perlcrcs > 1 ) {
        my $inc_lib_dir_list = join '', map {"    @{[ $_->lib_path ]}\n"} @inc_perlcrcs;

        $error_finding_lib_dir
            = "Found several lib directories with a .perlcrc in \@INC, as none was found from the cwd:\n"
            . $inc_lib_dir_list
            . 'Choose one with --lib';

    } elsif ( @inc_perlcrcs == 1 ) {
        warn "Using the lib directory @{[ $inc_perlcrcs[0]->lib_path ]} from \@INC, as none was found from the cwd.\n\n";
        return $inc_perlcrcs[0];
    }

    $error_finding_lib_dir                                          #
        ||= "Found no lib directory from the cwd or in \@INC.\n"    #
        . 'Choose one with --lib';

    App::perlc::UsageError->throw($error_finding_lib_dir);
}

sub _find_perlcrc_for_cli_lib {
    my %args = @_;

    my $lib_dir       = delete $args{lib_dir};
    my $is_config_add = delete $args{is_config_add};

    confess "Unrecognized parameters: @{[ keys %args ]}" if keys %args;

    my $lib_path = path($lib_dir);

    if ( !$lib_path->exists ) {
        App::perlc::UsageError->throw("The --lib $lib_path does not exist");
    }

    if ( !$lib_path->is_dir ) {
        App::perlc::UsageError->throw("The --lib $lib_path is not a directory");
    }

    my $perlcrc = _load_perlcrc_for_lib_dir(
        lib_path       => $lib_path,
        rename_missing => $is_config_add,
    );

    # Naming the lib dir vouches for the file in it, whoever owns it, but not for one
    # above it, as in a shared /tmp
    if ( !$perlcrc->is_in_lib_dir && $perlcrc->owner == -1 ) {
        App::perlc::UsageError->throw("@{[ $perlcrc->path ]} has a different owner than its lib directory, --lib $lib_path");
    }

    return $perlcrc;
}

# cwd_git_root is undef unless lib dir found from git's modules
sub _find_perlcrc_for_single_cwd_lib_dir {
    my %args = @_;

    my $perlcrc       = delete $args{cwd_perlcrc} or confess 'cwd_perlcrc is required';
    my $cwd_git_root  = delete $args{cwd_git_root};
    my $inc_perlcrcs  = delete $args{inc_perlcrcs} or confess 'inc_perlcrcs is required';
    my $is_config_add = delete $args{is_config_add};

    confess "Unrecognized parameters: @{[ keys %args ]}" if keys %args;

    my $lib_path = $perlcrc->lib_path;

    # Found from git's modules, not yet saved in .perlcrc
    my $is_unsaved = $cwd_git_root && !$perlcrc->is_saved && !$is_config_add;

    # lib at the git root is where anyone expects it: no notice, nor need to save it
    my $is_worth_saving = $is_unsaved && $lib_path ne $cwd_git_root->child('lib');

    # Copies in @INC sharing a namespace: may load in place of modules missing here
    my $is_in_inc    = any { -d && path($_)->realpath eq $lib_path->realpath } grep { !ref } @INC;
    my @inc_lib_dirs = map                                                          { $_->lib_path } @$inc_perlcrcs;
    my @copies
        = $is_in_inc
        ? ()
        : App::perlc::LibEntry->new( lib_dir => $lib_path )->lib_dirs_sharing_namespaces( among => \@inc_lib_dirs );

    # One notice for both; paths lined up so where clones differ stands out
    my $found_from = $is_unsaved      ? "the modules in the git repository at $cwd_git_root" : 'the cwd';
    my $to_save    = $is_worth_saving ? "To save it, run:\n    perlc config add\n"           : '';

    if (@copies) {
        my $inc_copies = join "\n           ", @copies;

        warn "Using the lib directory found from $found_from, not the copy in \@INC:\n"
            . "    cwd:   $lib_path\n"
            . "    \@INC:  $inc_copies\n"
            . "A module missing from the cwd's copy may load from the one in \@INC.\n"
            . "$to_save\n";
    } elsif ($is_worth_saving) {
        # Relative, as the repository's path follows; the root itself in full
        my $lib_dir_in_repo
            = $lib_path eq $cwd_git_root
            ? $lib_path
            : $lib_path->relative($cwd_git_root);

        warn "Using the lib directory $lib_dir_in_repo, found from $found_from.\n$to_save\n";
    }

    return $perlcrc;
}

# True if the search up from the cwd goes no higher than $dir: at a git root, the home
# dir, the filesystem root, or below another user's dir.  $dir has the cwd's owner, as
# every dir searched does.
sub does_search_stop_at {
    my $dir = shift;

    if ( App::perlc::Git->is_root($dir) || $dir->is_rootdir ) {
        return 1;
    }

    # On Windows, where every owner is the same, all that keeps the search from
    # other users' dirs
    my $home_dir = App::perlc::Path->home_dir;

    if ( $home_dir && $dir->is_same_as($home_dir) ) {
        return 1;
    }

    my $is_below_other_owner = $dir->parent->owner != $dir->owner;

    return $is_below_other_owner;
}

# $dir, then each dir above it, up to where the search stops
sub get_dirs_to_search {
    my $dir = shift;

    my @dirs_to_search = $dir;

    while ( !does_search_stop_at( $dirs_to_search[-1] ) ) {
        push @dirs_to_search, $dirs_to_search[-1]->parent;
    }

    return @dirs_to_search;
}

# Walk up from $dir (default cwd).  In each dir: its own .perlcrc, for it or a child, else
# its children's, for themselves only, sorted.  Else where the search stops, if a git
# root, lib dirs from its modules: those with a .perlcrc, at any depth, else the one
# holding most, else all.
# Returns git root if lib dirs are from its modules, else undef; then their Perlcrcs.
# Never another user's, as a .perlcrc can run commands: goes by the owner of $dir, not
# the user running perlc, who may be checking what root or a deploy user owns (#634).
# Dies with a usage error when it finds only those, rather than search further (#639).
sub search_cwd {
    my $dir = shift;

    $dir = path( $dir || App::perlc::Path->cwd )->absolute;

    my $owner = $dir->owner;

    # Can't tell whose the cwd is, as below a dir this user can't enter
    return if $owner == -1;

    my @dirs_to_search = get_dirs_to_search($dir);

    my $cwd_git_root;
    my @found_perlcrcs;    # Whoever owns them

    for my $dir_to_search (@dirs_to_search) {
        my $perlcrc = _load_perlcrc_in( $dir_to_search, $owner );

        if ( $perlcrc->is_saved ) {
            @found_perlcrcs = $perlcrc;
            last;
        }

        # Unreadable dir, as / under Termux, holds no lib dir: walk on (#475)
        my @children = eval { $dir_to_search->children };

        # One for a grandchild is another project's, as in a dir of checkouts
        if ( @found_perlcrcs = grep { $_->is_saved && $_->is_in_lib_dir } map { _load_perlcrc_in( $_, $owner ) } sort @children )
        {
            last;
        }
    }

    my $last_dir = $dirs_to_search[-1];

    if ( !@found_perlcrcs && App::perlc::Git->is_root($last_dir) ) {
        $cwd_git_root = $last_dir;

        my $git      = App::perlc::Git->new( root => $last_dir );
        my @perlcrcs = map { _load_perlcrc_for_lib_dir( lib_path => $_, owner => $owner ) } $git->lib_dirs_of_tracked_modules;
        my @saved_perlcrcs = grep { $_->is_saved } @perlcrcs;
        my $main_lib_dir   = $git->lib_dir_of_most_tracked_modules;

        @found_perlcrcs
            = @saved_perlcrcs ? @saved_perlcrcs
            : $main_lib_dir   ? App::perlc::Perlcrc->new( dir => $main_lib_dir )
            :                   @perlcrcs;
    }

    my @cwd_perlcrcs = grep { $_->lib_path->exists ? $_->owner == $owner : 1 } @found_perlcrcs;

    if ( @found_perlcrcs && !@cwd_perlcrcs ) {
        my $found_lib_dir_list = join '', map {"    @{[ $_->lib_path ]}\n"} @found_perlcrcs;

        App::perlc::UsageError->throw( "Not using a lib directory when it or its .perlcrc has a different owner than the cwd:\n"
                . $found_lib_dir_list
                . 'Choose the lib directory with --lib' );
    }

    for my $perlcrc ( grep { $_->is_saved } @cwd_perlcrcs ) {
        _confirm_lib_dir_exists($perlcrc);
        _confirm_only_perlcrc($perlcrc);
    }

    return ( $cwd_git_root, @cwd_perlcrcs );
}

# Perlcrcs of @INC dirs, each in the dir or in its parent, naming it, with the dir's
# owner, and saving the namespaces there; others ignored with warning, as one in
# site_perl by mistake.  Each once; lib dirs of cwd_perlcrcs left out.
sub get_inc_perlcrcs {
    my %args = @_;

    my $cwd_perlcrcs = delete $args{cwd_perlcrcs} || [];

    confess "Unrecognized parameters: @{[ keys %args ]}" if keys %args;

    # Seen: cwd lib dirs, then each dir, as @INC may hold one twice
    my %is_seen = map { $_->lib_path->realpath => 1 } @$cwd_perlcrcs;

    my @inc_perlcrcs;

    for my $inc_path ( map { path($_) } grep { !ref } @INC ) {
        next if $inc_path eq '.';                    # search_cwd already searched it
        next if !$inc_path->is_dir;                  # @INC may list missing dirs
        next if $is_seen{ $inc_path->realpath }++;

        my $perlcrc = eval { _load_perlcrc_for_lib_dir( lib_path => $inc_path, owner => $inc_path->owner ) };

        if ( !$perlcrc ) {
            my $usage_error = App::perlc::UsageError->caught($@) or die $@;

            # One above two @INC dirs is reported once
            if ( !$is_seen{$usage_error}++ ) {
                warn "Ignoring the .perlcrc for $inc_path in \@INC:\n$usage_error\n\n";
            }

            next;
        }

        next if !$perlcrc->is_saved;

        if ( $perlcrc->owner == -1 ) {
            warn "Ignoring @{[ $perlcrc->path ]} in \@INC, as its owner is not the owner of $inc_path.\n\n";
            next;
        }

        # Usually installed by mistake with the modules, beside others
        if ( my $difference = $perlcrc->namespace_difference ) {
            warn "Ignoring @{[ $perlcrc->path ]} in \@INC, as $difference.\n"
                . "If it was installed by mistake with other modules, delete it.\n"
                . "If perlc should check $inc_path, run perlc config add --lib $inc_path to update it.\n\n";
            next;
        }

        push @inc_perlcrcs, $perlcrc;
    }

    return @inc_perlcrcs;
}

# ------------------------------------------------------------------------------
# A lib dir's .perlcrc

# The .perlcrc in $dir, loaded; not is_saved if none.  With $owner, one owned by
# another is not read: its owner, -1, says not to use it
sub _load_perlcrc_in {
    my ( $dir, $owner ) = @_;

    my $perlcrc     = App::perlc::Perlcrc->new( dir => $dir );
    my $is_readable = !defined $owner || !$perlcrc->is_saved || $perlcrc->path->owner == $owner;

    if ($is_readable) {
        $perlcrc->load;
    }

    return $perlcrc;
}

# The .perlcrc in the dir above $dir, loaded, whoever owns it; not is_saved if none
sub _load_perlcrc_above {
    my $dir = shift;

    my $absolute_dir = _absolute_with_name($dir);

    # The root dir has none above it
    my $perlcrc
        = $absolute_dir->is_rootdir
        ? App::perlc::Perlcrc->new( dir => $absolute_dir, is_saved => 0 )
        : App::perlc::Perlcrc->new( dir => $absolute_dir->parent )->load;

    return $perlcrc;
}

# The .perlcrc for the lib dir at lib_path, loaded: in it, or above it and naming it; else
# one not is_saved.  owner as for _load_perlcrc_in, for one in the lib dir.  Dies with a
# usage error if there are two, or if the one above is for a lib dir that is gone,
# maybe renamed to this one: with rename_missing, it is made this one's instead.
sub _load_perlcrc_for_lib_dir {
    my %args = @_;

    my $lib_path       = delete $args{lib_path} or confess 'lib_path is required';
    my $owner          = delete $args{owner};
    my $rename_missing = delete $args{rename_missing};

    confess "Unrecognized parameters: @{[ keys %args ]}" if keys %args;

    my $perlcrc_in    = _load_perlcrc_in( $lib_path, $owner );
    my $perlcrc_above = _load_perlcrc_above($lib_path);

    my $perlcrc;

    if ( $perlcrc_in->is_saved && $perlcrc_in->is_in_lib_dir ) {
        $perlcrc = $perlcrc_in;
    } elsif ( _is_for_child( $perlcrc_above, $lib_path ) ) {
        $perlcrc = $perlcrc_above;
    } elsif ( $perlcrc_above->is_saved && !$perlcrc_above->lib_path->exists ) {
        if ($rename_missing) {
            $perlcrc_above->lib_dir( _absolute_with_name($lib_path)->basename );
            $perlcrc = $perlcrc_above;
        } else {
            _confirm_lib_dir_exists($perlcrc_above);
        }
    }

    if ($perlcrc) {
        _confirm_only_perlcrc($perlcrc);
    } else {
        # Even beside a file, which is for a child
        $perlcrc = App::perlc::Perlcrc->new( dir => $lib_path, is_saved => 0 );
    }

    return $perlcrc;
}

# True if $perlcrc is saved for $dir, a child of the dir it is in
sub _is_for_child {
    my ( $perlcrc, $dir ) = @_;

    my $is_for_child
        = $perlcrc->is_saved && !$perlcrc->is_in_lib_dir && $perlcrc->lib_path->exists && $perlcrc->lib_path->is_same_as($dir);

    return $is_for_child;
}

# Absolute, and not ending in .., so its parent and basename are right
sub _absolute_with_name {
    my $dir = shift;

    my $absolute_dir = $dir->absolute;

    if ( $absolute_dir->basename eq '..' ) {
        $absolute_dir = $absolute_dir->realpath;
    }

    return $absolute_dir;
}

# Dies with a usage error if the lib dir of $perlcrc is gone
sub _confirm_lib_dir_exists {
    my $perlcrc = shift;

    if ( !$perlcrc->lib_path->is_dir ) {
        App::perlc::UsageError->throw( "@{[ $perlcrc->path ]} is for the lib directory @{[ $perlcrc->lib_dir ]}, which is gone.\n"
                . 'If it was renamed, run perlc config add --lib <its new name>' );
    }

    return;
}

# Dies with a usage error if another .perlcrc shares the lib dir of $perlcrc: one in the
# child it is for, whatever that one is for, or one above for the dir it is in.  Goes
# by no precedence, nor by owner: someone has to delete one
sub _confirm_only_perlcrc {
    my $perlcrc = shift;

    my $shared_dir;
    my @paths;

    my $perlcrc_above = _load_perlcrc_above( $perlcrc->dir );

    if ( _is_for_child( $perlcrc_above, $perlcrc->dir ) ) {
        $shared_dir = $perlcrc_above->lib_path;
        @paths      = ( $perlcrc_above->path, $perlcrc->path );
    } elsif ( !$perlcrc->is_in_lib_dir ) {
        my $perlcrc_in = App::perlc::Perlcrc->new( dir => $perlcrc->lib_path );

        if ( $perlcrc_in->is_saved ) {
            $shared_dir = $perlcrc->lib_path;
            @paths      = ( $perlcrc->path, $perlcrc_in->path );
        }
    }

    if (@paths) {
        my $path_list = join '', map {"    $_\n"} @paths;

        App::perlc::UsageError->throw(
            "More than one .perlcrc for the lib directory $shared_dir:\n"    #
                . $path_list                                                 #
                . 'Delete one of them'
        );
    }

    return;
}

# Where perlc config add saves $perlcrc, as dir and lib_dir for its move_to; empty if
# where it is.  In the parent unless config_in_lib, or unless the search stops at the lib
# dir, so never finds one above it.  An existing one moves only when told to
sub find_where_to_save_perlcrc {
    my %args = @_;

    my $perlcrc          = delete $args{perlcrc} or confess 'perlcrc is required';
    my $config_in_lib    = delete $args{config_in_lib};
    my $config_in_parent = delete $args{config_in_parent};

    confess "Unrecognized parameters: @{[ keys %args ]}" if keys %args;

    my $lib_path        = _absolute_with_name( $perlcrc->lib_path );
    my $is_parent_unfit = does_search_stop_at($lib_path);

    if ( $config_in_parent && $is_parent_unfit ) {
        App::perlc::UsageError->throw("--config-in-parent: perlc never searches above $lib_path, so would not find the .perlcrc");
    }

    my $save_in_lib
        = $config_in_lib     ? 1
        : $config_in_parent  ? 0
        : $perlcrc->is_saved ? $perlcrc->is_in_lib_dir
        :                      $is_parent_unfit;

    my $is_there_already = $perlcrc->is_saved && ( $save_in_lib ? $perlcrc->is_in_lib_dir : !$perlcrc->is_in_lib_dir );

    return if $is_there_already;

    my $perlcrc_there = $save_in_lib ? _load_perlcrc_in($lib_path) : _load_perlcrc_above($lib_path);

    if ( $perlcrc_there->is_saved ) {
        my $suggestion = $save_in_lib ? '' : ".\nTo save one in $lib_path, give --config-in-lib";

        App::perlc::UsageError->throw(
            "@{[ $perlcrc_there->path ]} is already for the lib directory @{[ $perlcrc_there->lib_path ]}$suggestion");
    }

    my %where_to_save
        = $save_in_lib
        ? ( dir => $lib_path, lib_dir => '.' )
        : ( dir => $lib_path->parent, lib_dir => $lib_path->basename );

    return %where_to_save;
}

1;
