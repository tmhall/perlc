package App::perlc::Util;

use strict;
use warnings;

BEGIN {
    our @EXPORT_OK = qw(
        lib_root_for_module
        natural_sort_cmp
        perl_file_to_pkg
        perl_pkg_to_file
        shell_quote
    );
}

use Exporter qw(import);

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

# Quote for the shell, unless it is plainly safe as is
sub shell_quote {
    my $string = shift;

    return $string if $string =~ m{\A[\w./:=,+\@%-]+\z};

    $string =~ s/'/'\\''/g;

    return "'$string'";
}

1;

__END__
