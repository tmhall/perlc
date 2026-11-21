package App::perlc::Util;

use strict;
use warnings;

BEGIN {
    our @EXPORT_OK = qw(
        lazy_pod2usage
        lib_root_for_module
        natural_sort_cmp
        perl_file_to_pkg
        perl_pkg_to_file
        perl_quote
        shell_quote
    );
}

# No dependencies, test enforces: loads in compile check of others' repos,
# where any module here could hide their missing use
use Exporter qw(import);    # first, so a module loaded below can import from this one

# pod2usage, loading Pod::Usage only when called.  Validation runs at build,
# never in compile check, so Pod::Usage never loads there.
sub lazy_pod2usage {
    my @pod2usage_args = @_;

    require Pod::Usage;

    return Pod::Usage::pod2usage(@pod2usage_args);
}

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

        if ( $file eq $pkg_file ) {
            return '.';
        }

        if ( my ($root) = $file =~ m{\A(.+)/\Q$pkg_file\E\z}x ) {
            return $root;
        }
    }

    return;
}

# Perl single-quoted string literal, for generated code
#
#     perl_quote(q{it's});    # 'it\'s'
sub perl_quote {
    my $string = shift;

    my $quoted_string = "'" . $string =~ s{([\\'])}{\\$1}gr . "'";

    return $quoted_string;
}

# Shell quote, unless plainly safe as is
sub shell_quote {
    my $string = shift;

    if ( $string =~ m{\A[\w./:=,+\@%-]+\z} ) {
        return $string;
    }

    $string =~ s/'/'\\''/g;

    return "'$string'";
}

1;

__END__
