package MyCompileCheck::Util;

use strict;
use warnings;

BEGIN {
    our @EXPORT    = qw();
    our @EXPORT_OK = qw(
        natural_sort_cmp
        perl_file_to_pkg
        perl_pkg_to_file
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
    # The repository root is not a namespace
    $pkg =~ s{\.pm\z}{} or $pkg =~ s{[/]*\z}{/} if $pkg ne '';
    $pkg =~ s{/}{::}g;

    return $pkg;
}

sub perl_pkg_to_file {
    my $file = my $pkg = shift;

    $file =~ s{::\z}{} or $file .= ".pm";
    $file =~ s{::}{/}g;

    return $file;
}

1;

__END__
