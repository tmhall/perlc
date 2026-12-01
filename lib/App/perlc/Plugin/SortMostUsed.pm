package App::perlc::Plugin::SortMostUsed;

use strict;
use warnings;

use parent 'App::perlc::Plugin';

# Packages with the most direct users first, so a broken core package fails on
# its own, ahead of the packages that load it.  Also the example of an order
# worked out over the whole list, on the first on_build_sort call.

# Below IsolatedNamespace, as isolation is a requirement; above the default
sub build_sort_priority {
    return 50;
}

# More users first; equal counts left to lower priorities.  Counts worked out
# on the first call, from the packages being sorted.
sub on_build_sort {
    my ( $self, $relative_file_a, $relative_file_b ) = @_;

    my $user_count_for_pkg = $self->{user_count_for_pkg} //= $self->_user_count_for_pkg;

    my $most_used_cmp = $user_count_for_pkg->{ $relative_file_b->pkg } <=> $user_count_for_pkg->{ $relative_file_a->pkg };

    return $most_used_cmp;
}

# Count of distinct listed packages using each, found by regex in each file's
# source; a use it misses only changes the order
sub _user_count_for_pkg {
    my $self = shift;

    my @relative_files = $self->build->relative_files;

    my %user_count_for_pkg = map { $_->pkg => 0 } @relative_files;

    for my $relative_file (@relative_files) {
        my $full_path = $relative_file->full_path;

        open my $fh, '<', $full_path or die "Could not read $full_path: $!\n";
        my $source = do { local $/ = undef; <$fh> };
        close $fh or die "Could not read $full_path: $!\n";

        # Code only: no POD, nothing after __END__ or __DATA__
        $source =~ s/^ __(?:END|DATA)__ \b .*//msx;
        $source =~ s/^ =[a-zA-Z] .*? (?: ^=cut \b [^\n]* | \z )//msgx;

        # Every name in each use, require, use parent, use base, extends or
        # with statement; only listed packages count, so the rest, such as
        # parent, qw or an import list, falls away
        my %is_used_pkg;

        while ( $source =~ /^ \s* (?:use|require|extends|with) \s+ ([^;]*)/mgx ) {
            my $statement = $1;

            for my $name ( $statement =~ /([A-Za-z_] \w* (?: :: \w+ )*)/gx ) {
                if ( exists $user_count_for_pkg{$name} && $name ne $relative_file->pkg ) {
                    $is_used_pkg{$name} = 1;
                }
            }
        }

        for my $used_pkg ( keys %is_used_pkg ) {
            $user_count_for_pkg{$used_pkg}++;
        }
    }

    return \%user_count_for_pkg;
}

1;

__END__

=head1 NAME

App::perlc::Plugin::SortMostUsed - Compile check the packages with the most users first

=head1 SYNOPSIS

    perlc --plugin App::perlc::Plugin::SortMostUsed

Or save it as a default for the lib directory, or behind a custom option of your own:

    perlc config add --plugin App::perlc::Plugin::SortMostUsed
    perlc config add sort-most-used --description 'Check the most used packages first' \
        --plugin App::perlc::Plugin::SortMostUsed

=head1 DESCRIPTION

A failure in a core package is easiest to read when that package is compile checked first: its error comes first, with a short stack trace.  By default perlc checks a directory's packages before those of its subdirectories, which tends to put core packages first, but a top-level package is often a facade, such as MyApp.pm, that loads everything beneath it.  Its check then fails in whichever core package is broken, behind a long stack trace.

This plugin compile checks the packages used by the most other packages first.  A package's count is the number of packages being checked whose source names it in a C<use>, C<require>, C<use parent>, C<use base>, or Moose's C<extends> or C<with>.  A package used by none, such as a facade or a script's entry point, comes last.

Packages with the same count are left to any sort plugin with a lower build_sort_priority, and then to perlc's natural sort.  Its build_sort_priority is 50, below --isolated-namespace, so isolated namespaces still come last.

It is also the example of a sort worked out over the whole list of packages: its first on_build_sort call, described in L<App::perlc::Plugin>, reads each package being sorted once and counts its users, and every call compares two counts.

=head1 LIMITATIONS

Only direct users are counted.  A core package used by a few mid-level packages, which everything else uses, has a low count, and may come after the packages that load it.

The source is read with a regex, not compiled, so a package loaded at runtime, such as by a string C<require> or a class name in a variable, is not counted, and a statement inside a heredoc may be.  Either only changes the order.  A package left out by --ignore is not checked, so its uses are not counted either.

=head1 SEE ALSO

L<App::perlc::Plugin>, L<perlc>

=head1 AUTHOR

Miller Hall

=cut
