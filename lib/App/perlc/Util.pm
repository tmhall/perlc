package App::perlc::Util;

use strict;
use warnings;

BEGIN {
    our @EXPORT_OK = qw(
        lib_root_for_module
        namespaces_in_lib_dir
        natural_sort_cmp
        perl_file_to_pkg
        perl_pkg_to_file
        shell_quote
    );
}

use Exporter qw(import);
use List::Util qw(any);

sub natural_sort_cmp {
    my ( $string_a, $string_b ) = @_;

    # Zero-pad digit runs to 8, so numbers sort by value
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

# Lib dir of module $file (relative path): path minus file of first package
# in $content matching it.  '.' if $file is that file; undef if none matches.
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

# Namespaces of .pm files beneath Path::Tiny $dir, sorted.  Each top level
# one followed down while no module of its own and single child namespace.
#
#     namespaces_in_lib_dir( path('lib') );    # ('App::perlc')
sub namespaces_in_lib_dir {
    my $dir = shift;

    my @namespaces;

    my $children = child_namespaces_in_dir($dir);

    for my $name ( sort keys %$children ) {
        my $child = $children->{$name};

        # Down single child chains without module
        while ( !$child->{has_pm} ) {
            my $grandchildren = child_namespaces_in_dir( $child->{dir} );

            last if keys %$grandchildren != 1;

            my ($basename) = keys %$grandchildren;

            $name .= "::$basename";
            $child = $grandchildren->{$basename};
        }

        push @namespaces, $name;
    }

    return @namespaces;
}

# Namespaces directly in $dir, by name: Foo.pm, or Foo/ with module beneath
sub child_namespaces_in_dir {
    my $dir = shift;

    my %children;

    for my $path ( $dir->children ) {
        my $basename = $path->basename;

        if ( $path->is_file && $basename =~ /\A(\w+)\.pm\z/x ) {
            $children{$1}{has_pm} = 1;
        } elsif ( $path->is_dir && $basename =~ /\A(\w+)\z/x && dir_contains_module($path) ) {
            $children{$1}{dir} = $path;
        }
    }

    return \%children;
}

# True if module beneath $dir, via dirs named as packages.  Own files first:
# module near top ends search early.
sub dir_contains_module {
    my $dir = shift;

    my @package_dirs;

    for my $path ( $dir->children ) {
        my $basename = $path->basename;

        return 1 if $path->is_file && $basename =~ /\A\w+\.pm\z/x;

        if ( $path->is_dir && $basename =~ /\A\w+\z/x ) {
            push @package_dirs, $path;
        }
    }

    return any { dir_contains_module($_) } @package_dirs;
}

# Shell quote, unless plainly safe as is
sub shell_quote {
    my $string = shift;

    return $string if $string =~ m{\A[\w./:=,+\@%-]+\z};

    $string =~ s/'/'\\''/g;

    return "'$string'";
}

1;

__END__
