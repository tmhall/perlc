package App::perlc::LibEntry;

use strict;
use warnings;

use Carp qw(confess);
use List::Util qw(any);
use Moose;

use App::perlc::Util qw(perl_pkg_to_file);

use namespace::autoclean;

# Entry in lib dir: lib dir itself (root namespace ''), namespace (Foo::,
# a dir) or package (Foo, a .pm).  Foo.pm and Foo/ are two entries.
#
#     my $lib = App::perlc::LibEntry->new( lib_dir => path('lib') );
#     my @names = map { $_->name } $lib->children;    # ('App')

has 'lib_dir' => (
    is       => 'ro',
    isa      => 'Path::Tiny',
    required => 1,
);

# Foo::Bar for package, Foo::Bar:: for namespace, '' for lib dir
has 'pkg' => (
    is      => 'ro',
    isa     => 'Str',
    default => '',
);

sub BUILD {
    my $self = shift;

    my $pkg = $self->pkg;

    if ( !$self->is_lib_dir && $pkg !~ /\A\w+(?:::\w+)*(?:::)?\z/x ) {
        confess "pkg '$pkg' is not a package or namespace";
    }

    return;
}

# The lib dir itself, root namespace ''
sub is_lib_dir {
    my $self = shift;

    return $self->pkg eq '';
}

sub is_namespace {
    my $self = shift;

    return $self->is_lib_dir || $self->pkg =~ /::\z/;
}

sub is_package {
    my $self = shift;

    return !$self->is_namespace;
}

# pkg without trailing ::, so Foo.pm and Foo/ share name Foo
sub name {
    my $self = shift;

    return $self->pkg =~ s/::\z//r;
}

# Relative to lib dir: Foo/Bar.pm, Foo/Bar, or '.' for lib dir
sub file {
    my $self = shift;

    return $self->is_lib_dir ? '.' : perl_pkg_to_file( $self->pkg );
}

sub path {
    my $self = shift;

    return $self->lib_dir->child( $self->file );
}

sub exists {    ## no critic (ProhibitBuiltinHomonyms) a method, so never confused with the builtin
    my $self = shift;

    return $self->is_namespace ? $self->path->is_dir : $self->path->is_file;
}

# Entries directly in namespace, from files and dirs named as packages.
# Sorted by name, package before namespace of same name.
sub children {
    my ( $self, %args ) = @_;

    my $is_or_contains_package = delete $args{is_or_contains_package};
    my $unique_name            = delete $args{unique_name};

    confess "Unrecognized parameters: @{[ keys %args ]}" if keys %args;

    confess "children of package '@{[ $self->pkg ]}'" if $self->is_package;

    my @children;

    for my $path ( $self->path->children ) {
        next
            unless my $basename
            = $path->is_file && $path->basename =~ /\A(\w+)\.pm\z/x ? $1
            : $path->is_dir  && $path->basename =~ /\A(\w+)\z/x     ? "$1::"
            :                                                         undef;

        my $child = __PACKAGE__->new(
            lib_dir => $self->lib_dir,
            pkg     => $self->pkg . $basename,
        );

        push @children, $child;
    }

    my @sorted = sort { $a->name cmp $b->name || $a->is_namespace <=> $b->is_namespace } @children;

    if ($is_or_contains_package) {
        @sorted = grep { $_->is_package || $_->contains_package } @sorted;
    }

    # Sorted above: package before namespace, so package kept
    if ($unique_name) {
        my %seen_name;

        @sorted = grep { !$seen_name{ $_->name }++ } @sorted;
    }

    return @sorted;
}

# True if package anywhere beneath namespace.  Own packages first: package
# near top ends search early.
sub contains_package {
    my $self = shift;

    confess "contains_package of package '@{[ $self->pkg ]}'" if $self->is_package;

    my @children = $self->children;

    return 1 if any { $_->is_package } @children;

    return any { $_->contains_package } @children;
}

__PACKAGE__->meta->make_immutable;

1;

__END__
