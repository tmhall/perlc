package App::perlc::Util;

use strict;
use warnings;

BEGIN {
    our @EXPORT_OK = qw(
        lib_dirs_sharing_namespaces
        lib_root_for_module
        namespaces_in_lib_dir
        natural_sort_cmp
        perl_file_to_pkg
        perl_pkg_to_file
        shell_quote
    );
}

use Exporter qw(import);    # first, so a module loaded below can import from this one

use Carp qw(confess);
use List::Util qw(any);

# Circular, as App::perlc::LibEntry also uses this package
use App::perlc::LibEntry;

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

# Namespaces of packages beneath Path::Tiny $lib_dir, sorted.  Each top level
# one followed down while no package of its own and single child.  With
# as_finely_as, also down into any namespace holding one of those, so they are
# named as finely: App::perlc beside App::Ack, not App.  One argument: the
# lib_dir.
#
#     namespaces_in_lib_dir( path('lib') );    # ('App::perlc')
#     namespaces_in_lib_dir( lib_dir => path('site'), as_finely_as => ['App::perlc'] );    # ('App::Ack', 'App::perlc')
sub namespaces_in_lib_dir {    ## no critic (RequireArgUnpacking) one argument: the lib_dir
    my %args = @_ == 1 ? ( lib_dir => @_ ) : @_;

    my $lib_dir      = delete $args{lib_dir}      // confess 'lib_dir is required';
    my $as_finely_as = delete $args{as_finely_as} // [];

    confess "Unrecognized parameters: @{[ keys %args ]}" if keys %args;

    my %is_given_namespace = map { $_ => 1 } @$as_finely_as;

    # Every namespace above one given: App for App::perlc, and A::B, A for A::B::C
    my %holds_given_namespace;

    for my $given_namespace (@$as_finely_as) {
        my $holder = $given_namespace;

        while ( $holder =~ s/::\w+\z// ) {
            $holds_given_namespace{$holder} = 1;
        }
    }

    my @namespaces;
    my $lib_entry = App::perlc::LibEntry->new( lib_dir => $lib_dir );
    my @entries   = $lib_entry->children( is_or_contains_package => 1, unique_name => 1 );

    while ( my $entry = shift @entries ) {
        my $name = $entry->name;

        if ( $is_given_namespace{$name} ) {
            push @namespaces, $name;
            next;
        }

        # Holds a namespace given: its children in its place, keeping order
        if ( $entry->is_namespace && $holds_given_namespace{$name} ) {
            unshift @entries, $entry->children( is_or_contains_package => 1, unique_name => 1 );
            next;
        }

        # Down single child chains without package
        while ( $entry->is_namespace ) {
            my @children = $entry->children( is_or_contains_package => 1, unique_name => 1 );

            last if @children != 1;

            ($entry) = @children;
        }

        push @namespaces, $entry->name;
    }

    return @namespaces;
}

# Lib dirs of $among sharing a namespace with lib dir $of, per
# namespaces_in_lib_dir.  Path::Tiny objects, in $among's order
#
#     lib_dirs_sharing_namespaces( of => path('lib'), among => [ map { path($_) } @INC ] );
sub lib_dirs_sharing_namespaces {
    my %args = @_;

    my $of    = delete $args{of}    // confess 'Missing parameter: of';
    my $among = delete $args{among} // confess 'Missing parameter: among';

    confess "Unrecognized parameters: @{[ keys %args ]}" if keys %args;

    my %is_namespace_of = map { $_ => 1 } namespaces_in_lib_dir($of);

    my @lib_dirs_sharing_namespaces = grep {
        any { $is_namespace_of{$_} }
            namespaces_in_lib_dir($_)
    } @$among;

    return @lib_dirs_sharing_namespaces;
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
