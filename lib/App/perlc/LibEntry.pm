package App::perlc::LibEntry;

use strict;
use warnings;

use Carp qw(confess);
use List::Util qw(any);
use Moose;
use Scalar::Util qw(refaddr);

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

# Entries directly in namespace: files and dirs named as packages.
# Symlinks followed, as perl does; loop back to a dir above skipped.
# Sorted by name, package before namespace of same name.
sub children {
    my ( $self, %args ) = @_;

    my $is_or_contains_package = delete $args{is_or_contains_package};
    my $unique_name            = delete $args{unique_name};

    confess "Unrecognized parameters: @{[ keys %args ]}" if keys %args;

    confess "children of package '@{[ $self->pkg ]}'" if $self->is_package;

    # Real paths of this namespace's dir and each above it, to lib dir.
    # Symlinked dir leading back to one is a loop: not followed.
    my %is_open_dir = do {
        my @names = split /::/, $self->name;

        map { $self->lib_dir->child( @names[ 0 .. $_ - 1 ] )->realpath => 1 } 0 .. @names;
    };

    my @children;

    for my $path ( $self->path->children ) {
        my $basename
            = $path->is_file && $path->basename =~ /\A(\w+)\.pm\z/x ? $1
            : $path->is_dir  && $path->basename =~ /\A(\w+)\z/x     ? "$1::"
            :                                                         undef;

        next if !$basename;

        next if $path->is_dir && $is_open_dir{ $path->realpath };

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

# Walk beneath namespace, like File::Find with preprocess.
#   convert:    entry to what callbacks get; default, entry itself
#   preprocess: namespace's children, converted; returns ones to walk, in
#               order.  Namespace left out skips all beneath it.
#   wanted:     each kept: packages first, then each namespace, then its contents
#
# Unlike File::Find: wanted never gets start namespace; callbacks get entry as
# argument, not $_; cwd unchanged; symlinks followed, except loops.
#
#     $lib->find(
#         convert    => sub { my ($entry) = @_; ...; return $converted },
#         preprocess => sub { my @converted = @_; ...; return @kept },
#         wanted     => sub { my ($converted) = @_; ... },
#     );
sub find {
    my ( $self, %args ) = @_;

    my $convert_sub    = delete $args{convert}    // sub { $_[0] };
    my $preprocess_sub = delete $args{preprocess} // sub {@_};
    my $wanted_sub     = delete $args{wanted}     // confess 'wanted is required';

    confess "Unrecognized parameters: @{[ keys %args ]}" if keys %args;

    confess "find in package '@{[ $self->pkg ]}'" if $self->is_package;

    # Namespaces to walk, next first.  Start namespace has no converted: not wanted
    my @namespaces_to_walk = ( { lib_entry => $self } );

    while ( my $namespace_to_walk = shift @namespaces_to_walk ) {
        my $namespace           = $namespace_to_walk->{lib_entry};
        my $converted_namespace = $namespace_to_walk->{converted};

        if ($converted_namespace) {
            $wanted_sub->($converted_namespace);
        }

        my ( @converted, %entry_of_converted );

        for my $child ( $namespace->children ) {
            my $converted = $convert_sub->($child);

            push @converted, $converted;
            $entry_of_converted{ refaddr $converted } = $child;
        }

        my @kept_entries;

        for my $kept ( $preprocess_sub->(@converted) ) {
            my $lib_entry = ref $kept && $entry_of_converted{ refaddr $kept }
                or confess "preprocess returned '$kept', not one it was given";

            push @kept_entries, { lib_entry => $lib_entry, converted => $kept };
        }

        for my $package ( grep { $_->{lib_entry}->is_package } @kept_entries ) {
            $wanted_sub->( $package->{converted} );
        }

        # In front, so each walked, with what is beneath it, before its siblings
        unshift @namespaces_to_walk, grep { $_->{lib_entry}->is_namespace } @kept_entries;
    }

    return;
}

__PACKAGE__->meta->make_immutable;

1;

__END__
