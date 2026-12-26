package App::perlc::Git;

use strict;
use warnings;

use List::Util qw(
    first
    sum
);

use App::perlc::OO;
use App::perlc::Util qw(
    any
    lib_root_for_module
);

# Git repo, for finding lib dir to compile check when no .perlcrc saved
#
#     if ( App::perlc::Git->is_root($dir) ) {
#         my @lib_dirs = App::perlc::Git->new( root => $dir )->lib_dirs_of_tracked_modules;
#     }

# Repo's top dir, holding the .git: an App::perlc::Path
has root => ( required => 1 );

# Dirs of modules not to compile check, such as t/lib
my %IS_EXCLUDED_DIR = map { $_ => 1 } qw(t xt inc blib local eg examples);

# { 'perl/lib' => 12, ... }, relative to root, each module placed by its package.
# Kept, as it reads every module
has _module_count_by_lib_dir => (
    default => sub {
        my $self = shift;

        my %module_count_by_lib_dir;

        for my $file ( $self->pm_files ) {
            # Raw: only package lines needed, and those are ascii
            my $content = eval { $self->root->child($file)->slurp_raw } or next;
            my $lib_dir = lib_root_for_module( $file, $content )        or next;

            next if any { $IS_EXCLUDED_DIR{$_} } split m{/}, $lib_dir;

            $module_count_by_lib_dir{$lib_dir}++;
        }

        return \%module_count_by_lib_dir;
    },
);

# True if $dir is a git repo's top dir.  .git is a file in a worktree or submodule
sub is_root {
    my ( $class, $dir ) = @_;

    return $dir->child('.git')->exists;
}

# Most modules first, then by name: the order an error lists them in
sub lib_dirs_of_tracked_modules {
    my $self = shift;

    my $module_count_by_lib_dir = $self->_module_count_by_lib_dir;

    my @lib_dirs = sort { $module_count_by_lib_dir->{$b} <=> $module_count_by_lib_dir->{$a} || $a cmp $b }
        keys %$module_count_by_lib_dir;

    my @lib_dir_paths = map { $self->root->child($_) } @lib_dirs;

    return @lib_dir_paths;
}

# Undef if no lib dir holds more than half
sub lib_dir_of_most_tracked_modules {
    my $self = shift;

    my $module_count_by_lib_dir = $self->_module_count_by_lib_dir;
    my $module_count            = sum( 0, values %$module_count_by_lib_dir );

    my $lib_dir = first { $module_count_by_lib_dir->{$_} > $module_count / 2 } keys %$module_count_by_lib_dir;

    return if !defined $lib_dir;

    return $self->root->child($lib_dir);
}

# .pm files tracked in repo, relative to root; none if git can't list them
sub pm_files {
    my $self = shift;

    my $output = $self->_git_output(qw(ls-files -z -- *.pm)) or return;

    return split /\0/, $output;
}

# Branch checked out; none if HEAD detached or git can't tell
sub branch {
    my $self = shift;

    my $branch = $self->_git_output(qw(symbolic-ref --short -q HEAD)) or return;

    chomp $branch;

    return length $branch ? $branch : ();
}

# STDOUT of git @args, run in root; undef if it can't run or fails
sub _git_output {
    my ( $self, @args ) = @_;

    open my $fh, '-|', 'git', '-C', $self->root->stringify, @args
        or return;

    my $output = do { local $/ = undef; <$fh> };

    close $fh or return;

    return $output;
}

1;

__END__
