package App::perlc::Git;

use strict;
use warnings;

use List::Util qw(any);
use Moose;

use App::perlc::Util qw(lib_root_for_module);

use namespace::autoclean;

# A git repository, from which the lib directory to compile check can be
# found when no .perlcrc has been saved for it.
#
#     if ( App::perlc::Git->is_root($dir) ) {
#         my @lib_dirs = App::perlc::Git->new( root => $dir )->lib_dirs;
#     }

# The top directory of the repository, which holds the .git
has 'root' => (
    is       => 'ro',
    isa      => 'Path::Tiny',
    required => 1,
);

# Directories of modules that are not the ones to compile check, such as t/lib
my %IS_EXCLUDED_DIR = map { $_ => 1 } qw(t xt inc blib local eg examples);

# True when $dir is the top directory of a git repository.  The .git is a file
# rather than a directory in a worktree or submodule.
sub is_root {
    my ( $class, $dir ) = @_;

    return $dir->child('.git')->exists;
}

# The lib directory of the repository, as the one that holds a majority of
# its modules, each placed by its package.  Without a majority, every lib
# directory found is returned, most modules first, so that the choice can be
# left to the user.
sub lib_dirs {
    my $self = shift;

    my %modules_in;

    for my $file ( $self->pm_files ) {
        # Raw, as only the package lines are needed, and those are ascii
        my $content = eval { $self->root->child($file)->slurp_raw } // next;
        my $lib_dir = lib_root_for_module( $file, $content )        // next;

        next if any { $IS_EXCLUDED_DIR{$_} } split m{/}, $lib_dir;

        $modules_in{$lib_dir}++;
    }

    my @lib_dirs = sort { $modules_in{$b} <=> $modules_in{$a} || $a cmp $b } keys %modules_in;

    my $total = 0;
    $total += $_ for values %modules_in;

    @lib_dirs = $lib_dirs[0] if @lib_dirs && $modules_in{ $lib_dirs[0] } * 2 > $total;

    return map { $self->root->child($_) } @lib_dirs;
}

# The .pm files tracked in the repository, relative to its root.  None when
# git cannot list them.
sub pm_files {
    my $self = shift;

    open my $fh, '-|', 'git', '-C', $self->root->stringify, 'ls-files', '-z', '--', '*.pm'
        or return;

    my $output = do { local $/ = undef; <$fh> };

    close $fh or return;

    return split /\0/, $output;
}

# The branch checked out in the repository.  None when HEAD is detached, or
# when git cannot tell.
sub branch {
    my $self = shift;

    open my $fh, '-|', 'git', '-C', $self->root->stringify, 'symbolic-ref', '--short', '-q', 'HEAD'
        or return;

    my $branch = do { local $/ = undef; <$fh> };

    close $fh or return;

    chomp $branch;

    return length $branch ? $branch : ();
}

__PACKAGE__->meta->make_immutable;

1;

__END__
