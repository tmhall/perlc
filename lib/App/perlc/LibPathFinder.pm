package App::perlc::LibPathFinder;

use strict;
use warnings;

BEGIN {
    our @EXPORT_OK = (    ## no critic (ProhibitQuotedWordLists) qw can't hold comments
        'find_perlcrc',
        'get_inc_lib_dirs',    # exported for tests
        'search_cwd',          # exported for tests
    );
}

use Carp qw(confess);
use Exporter qw(import);

use App::perlc::Git;    # after import: may load this module back
use App::perlc::LibEntry;
use App::perlc::Path qw(path);
use App::perlc::Perlcrc qw(
    dir_contains_perlcrc
);
use App::perlc::UsageError;
use App::perlc::Util qw(
    any
);

# Finds the lib dir to compile check: from --lib, else up from the cwd, else in @INC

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
        return _find_perlcrc_for_cli_lib($cli_lib_dir);
    }

    my ( $cwd_git_root, @cwd_lib_dirs ) = search_cwd();
    my @inc_lib_dirs = get_inc_lib_dirs( cwd_lib_dirs => \@cwd_lib_dirs );

    my $error_finding_lib_dir;

    # One branch per way lib dir is found, in order of preference
    if ( @cwd_lib_dirs > 1 ) {    ## no critic (ProhibitCascadingIfElse)
        my $cwd_lib_dir_list = join '', map {"    $_\n"} @cwd_lib_dirs;

        # All have a .perlcrc, or none
        if ( dir_contains_perlcrc( $cwd_lib_dirs[0] ) ) {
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
            confess "Found several lib directories, none with a .perlcrc, outside a git repository: @cwd_lib_dirs";
        }

    } elsif ( @cwd_lib_dirs == 1 ) {
        return _find_perlcrc_for_single_cwd_lib_dir(
            cwd_lib_dir   => $cwd_lib_dirs[0],
            cwd_git_root  => $cwd_git_root,
            inc_lib_dirs  => \@inc_lib_dirs,
            is_config_add => $is_config_add,
        );

    } elsif ($cwd_git_root) {
        # @INC not searched: cwd is in a git repo, other than any there
        $error_finding_lib_dir
            = "Found no lib directory from the modules in the git repository at $cwd_git_root.\n"
            . 'Choose the lib directory with --lib';

    } elsif ( @inc_lib_dirs > 1 ) {
        my $inc_lib_dir_list = join '', map {"    $_\n"} @inc_lib_dirs;

        $error_finding_lib_dir
            = "Found several lib directories with a .perlcrc in \@INC, as none was found from the cwd:\n"
            . $inc_lib_dir_list
            . 'Choose one with --lib';

    } elsif ( @inc_lib_dirs == 1 ) {
        warn "Using the lib directory $inc_lib_dirs[0] from \@INC, as none was found from the cwd.\n\n";
        return App::perlc::Perlcrc->new( lib_path => $inc_lib_dirs[0] )->load;
    }

    $error_finding_lib_dir                                          #
        ||= "Found no lib directory from the cwd or in \@INC.\n"    #
        . 'Choose one with --lib';

    App::perlc::UsageError->throw($error_finding_lib_dir);
}

sub _find_perlcrc_for_cli_lib {
    my $lib_dir = shift;

    my $lib_path = path($lib_dir);

    if ( !$lib_path->exists ) {
        App::perlc::UsageError->throw("The --lib $lib_path does not exist");
    }

    if ( !$lib_path->is_dir ) {
        App::perlc::UsageError->throw("The --lib $lib_path is not a directory");
    }

    return App::perlc::Perlcrc->new( lib_path => $lib_path )->load;
}

# cwd_git_root is undef unless lib dir found from git's modules
sub _find_perlcrc_for_single_cwd_lib_dir {
    my %args = @_;

    my $lib_path      = delete $args{cwd_lib_dir} or confess 'cwd_lib_dir is required';
    my $cwd_git_root  = delete $args{cwd_git_root};
    my $inc_lib_dirs  = delete $args{inc_lib_dirs} or confess 'inc_lib_dirs is required';
    my $is_config_add = delete $args{is_config_add};

    confess "Unrecognized parameters: @{[ keys %args ]}" if keys %args;

    # Found from git's modules, not yet saved in .perlcrc
    my $is_unsaved = $cwd_git_root && !dir_contains_perlcrc($lib_path) && !$is_config_add;

    # lib at the git root is where anyone expects it: no notice, nor need to save it
    my $is_worth_saving = $is_unsaved && $lib_path ne $cwd_git_root->child('lib');

    # Copies in @INC sharing a namespace: may load in place of modules missing here
    my $is_in_inc = any { -d && path($_)->realpath eq $lib_path->realpath } grep { !ref } @INC;
    my @copies
        = $is_in_inc
        ? ()
        : App::perlc::LibEntry->new( lib_dir => $lib_path )->lib_dirs_sharing_namespaces( among => $inc_lib_dirs );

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

    # After the notices, which print even if it is badly formed
    return App::perlc::Perlcrc->new( lib_path => $lib_path )->load;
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

# Walk up from $dir (default cwd): lib dirs are subdirs with .perlcrc, sorted; else
# where the search stops, that dir if it has a .perlcrc; else at a git root, lib dirs from
# its modules: those with a .perlcrc, at any depth, else the one holding most, else all.
# Returns git root if lib dirs are from its modules, else undef; then lib dirs.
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
    my @found_lib_dirs;    # Whoever owns them

    for my $dir_to_search (@dirs_to_search) {
        # Unreadable dir, as / under Termux, holds no lib dir: walk on (#475)
        my @children = eval { $dir_to_search->children };

        if ( @found_lib_dirs = sort grep { dir_contains_perlcrc($_) } @children ) {
            last;
        }
    }

    if ( !@found_lib_dirs ) {
        my $last_dir = $dirs_to_search[-1];

        # Its parent isn't searched, so it may itself be the lib dir
        if ( dir_contains_perlcrc($last_dir) ) {
            @found_lib_dirs = $last_dir;

        } elsif ( App::perlc::Git->is_root($last_dir) ) {
            $cwd_git_root = $last_dir;

            my $git            = App::perlc::Git->new( root => $last_dir );
            my @lib_dirs       = $git->lib_dirs_of_tracked_modules;
            my @saved_lib_dirs = grep { dir_contains_perlcrc($_) } @lib_dirs;
            my $main_lib_dir   = $git->lib_dir_of_most_tracked_modules;

            @found_lib_dirs
                = @saved_lib_dirs ? @saved_lib_dirs
                : $main_lib_dir   ? $main_lib_dir
                :                   @lib_dirs;
        }
    }

    my @cwd_lib_dirs = grep { App::perlc::Perlcrc->new( lib_path => $_ )->owner == $owner } @found_lib_dirs;

    if ( @found_lib_dirs && !@cwd_lib_dirs ) {
        my $found_lib_dir_list = join '', map {"    $_\n"} @found_lib_dirs;

        App::perlc::UsageError->throw( "Not using a lib directory when it or its .perlcrc has a different owner than the cwd:\n"
                . $found_lib_dir_list
                . 'Choose the lib directory with --lib' );
    }

    return ( $cwd_git_root, @cwd_lib_dirs );
}

# @INC dirs with a well-formed .perlcrc saving the namespaces there; others ignored
# with warning, as one in site_perl by mistake.  Each once; cwd_lib_dirs left out.
sub get_inc_lib_dirs {
    my %args = @_;

    my $cwd_lib_dirs = delete $args{cwd_lib_dirs} || [];

    confess "Unrecognized parameters: @{[ keys %args ]}" if keys %args;

    # Seen: cwd lib dirs, then each dir, as @INC may hold one twice
    my %is_seen = map { $_->realpath => 1 } @$cwd_lib_dirs;

    my @inc_lib_dirs;

    for my $inc_path ( map { path($_) } grep { !ref } @INC ) {
        next if $inc_path eq '.';                    # search_cwd already searched it
        next if !$inc_path->is_dir;                  # @INC may list missing dirs
        next if $is_seen{ $inc_path->realpath }++;

        my $perlcrc = App::perlc::Perlcrc->new( lib_path => $inc_path );

        next if !$perlcrc->path->exists;

        # Load error names the file, as warning does: "it" instead
        if ( !eval { $perlcrc->load; 1 } ) {
            my $usage_error = App::perlc::UsageError->caught($@) or die $@;
            my $load_error  = "$usage_error";

            my $perlcrc_path = $perlcrc->path;
            $load_error =~ s/\A\Q$perlcrc_path\E /it /;

            warn "Ignoring $perlcrc_path in \@INC, as $load_error.\n";
            next;
        }

        # Usually installed by mistake with the modules, beside others
        if ( my $difference = $perlcrc->namespace_difference ) {
            warn "Ignoring @{[ $perlcrc->path ]} in \@INC, as $difference.\n"
                . "If it was installed by mistake with other modules, delete it.\n"
                . "If perlc should check $inc_path, run perlc config add --lib $inc_path to update it.\n\n";
            next;
        }

        push @inc_lib_dirs, $inc_path;
    }

    return @inc_lib_dirs;
}

1;
