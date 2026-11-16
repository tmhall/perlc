package App::perlc::Util;

use strict;
use warnings;

BEGIN {
    our @EXPORT_OK = qw(
        lib_root_for_module
        natural_sort_cmp
        observed_namespaces
        perl_file_to_pkg
        perl_pkg_to_file
        shell_quote
    );
}

use Exporter qw(import);
use List::Util qw(any);

sub natural_sort_cmp {
    my ( $string_a, $string_b ) = @_;

    # Natural Sort Numbers
    my ( $padded_string_a, $padded_string_b ) = map {s{(?<!\d)(?=(\d+))}{ '0' x (8 - length $1) }egr} ( $string_a, $string_b );

    return $padded_string_a cmp $padded_string_b;
}

sub perl_file_to_pkg {
    my $pkg = my $file = shift;

    $pkg =~ s{\A\.(?:/|\z)}{};

    if ( $pkg ne '' ) {
        $pkg =~ s{\.pm\z}{} or $pkg =~ s{[/]*\z}{/};
        $pkg =~ s{/}{::}g;
    }

    return $pkg;
}

sub perl_pkg_to_file {
    my $file = my $pkg = shift;

    $file =~ s{::\z}{} or $file .= ".pm";
    $file =~ s{::}{/}g;

    return $file;
}

# The lib directory of the module $file, a relative path, found by removing
# the file of a package declared in its $content from the end of the path.
# The first package that matches the path is used, so that other packages in
# the file, or in its pod, are passed over.  '.' when $file is the package
# file itself, and undef when no package matches the path.
#
#     lib_root_for_module( 'lib/Foo/Bar.pm', "package Foo::Bar;\n" );    # lib
sub lib_root_for_module {
    my ( $file, $content ) = @_;

    while ( $content =~ /^[ \t]*package[ \t]+([A-Za-z_]\w*(?:::\w+)*)/mgx ) {
        my $pkg_file = perl_pkg_to_file($1);

        return '.' if $file eq $pkg_file;

        my ($root) = $file =~ m{\A(.+)/\Q$pkg_file\E\z}x;
        return $root if defined $root;
    }

    return;
}

# The namespaces observed in the Path::Tiny $dir, sorted, from the .pm files
# beneath it.  Each top level namespace is followed down while it has no
# module of its own and a single child namespace, so that App/perlc.pm and
# App/perlc/ give App::perlc, while Foo.pm and Foo/ give Foo.
#
#     observed_namespaces( path('lib') );    # ('App::perlc')
sub observed_namespaces {
    my $dir = shift;

    my @namespaces;

    my $children = namespace_children($dir);

    for my $name ( sort keys %$children ) {
        my $child = $children->{$name};

        # Down single child chains without a module
        while ( !$child->{has_pm} ) {
            my $grandchildren = namespace_children( $child->{dir} );

            last if keys %$grandchildren != 1;

            my ($basename) = keys %$grandchildren;

            $name .= "::$basename";
            $child = $grandchildren->{$basename};
        }

        push @namespaces, $name;
    }

    return @namespaces;
}

# Namespaces directly in $dir, keyed by name: Foo for Foo.pm, or for Foo/
# with a module beneath it
sub namespace_children {
    my $dir = shift;

    my %children;

    for my $path ( $dir->children ) {
        my $basename = $path->basename;

        if ( $path->is_file && $basename =~ /\A(\w+)\.pm\z/x ) {
            $children{$1}{has_pm} = 1;
        } elsif ( $path->is_dir && $basename =~ /\A(\w+)\z/x && contains_pm($path) ) {
            $children{$1}{dir} = $path;
        }
    }

    return \%children;
}

# True when a module is beneath $dir, through directories named as packages.
# Its own files first, so a module near the top ends the search early.
sub contains_pm {
    my $dir = shift;

    my @package_dirs;

    for my $path ( $dir->children ) {
        my $basename = $path->basename;

        return 1 if $path->is_file && $basename =~ /\A\w+\.pm\z/x;

        if ( $path->is_dir && $basename =~ /\A\w+\z/x ) {
            push @package_dirs, $path;
        }
    }

    return any { contains_pm($_) } @package_dirs;
}

# Quote for the shell, unless it is plainly safe as is
sub shell_quote {
    my $string = shift;

    return $string if $string =~ m{\A[\w./:=,+\@%-]+\z};

    $string =~ s/'/'\\''/g;

    return "'$string'";
}

1;

__END__
