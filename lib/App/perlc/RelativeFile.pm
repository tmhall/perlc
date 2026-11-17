package App::perlc::RelativeFile;

use strict;
use warnings;

use Path::Tiny qw(path);
use Pod::Usage qw(pod2usage);
use List::Util qw(any);
use Moose;

# Circular: App::perlc also uses this package; only needed at runtime
use App::perlc ();
use App::perlc::Util qw(
    perl_file_to_pkg
    perl_pkg_to_file
);

use namespace::autoclean;

# Existing file, dir, package or namespace in repo, as given to an option.  Dirs
# keep a trailing "/", namespaces "::", so Foo/Bar/ is Foo::Bar::

# Command line option, for error messages
has 'option' => (
    is       => 'ro',
    isa      => 'Str',
    required => 1,
);

# As given on the command line
has 'value' => (
    is       => 'ro',
    isa      => 'Str',
    required => 1,
);

has 'is_namespace' => (
    is  => 'rw',
    isa => 'Str',
);

has 'pkg' => (
    is       => 'ro',
    lazy     => 1,
    init_arg => undef,
    builder  => '_build_pkg',
);

has 'file' => (
    is       => 'ro',
    lazy     => 1,
    init_arg => undef,
    default  => sub { perl_pkg_to_file( $_[0]->pkg ) },
);

# Validate now, not on first use
sub BUILD {
    my $self = shift;

    $self->pkg;

    if ( !$self->exists ) {
        pod2usage(
            -msg =>
                "@{[ $self->option ]} @{[ $self->value ]} does not match anything in @{[ App::perlc->instance->repository_path ]}",
            -verbose => 0,
        );
    }

    return;
}

# A "/" or ".pm" ending makes a path, else a package.  is_namespace: package
# made a namespace, .pm path an error
sub _build_pkg {
    my $self = shift;

    my $value = $self->value;

    if ( $value !~ m{/|\.pm\z} ) {
        if ( $self->is_namespace ) {
            $value =~ s/[:]*\z/::/;
        } elsif ( $value =~ /::\z/ ) {
            $self->is_namespace(1);
        }

        return $value;
    }

    my $relative_path = path($value);

    if ( $relative_path->is_absolute || any { $_ eq '..' } split m{/}, $relative_path ) {
        pod2usage( -msg => "@{[ $self->option ]} path must be relative to the repository: $value", -verbose => 0 );
    }

    # Any other path already a dir
    if ( $self->is_namespace && $value =~ /\.pm\z/ ) {
        pod2usage( -msg => "@{[ $self->option ]} $value must be a namespace or directory, not a file", -verbose => 0 );
    }

    my $pkg = perl_file_to_pkg( $relative_path->stringify );

    $self->is_namespace(1) if $pkg =~ /::\z/;

    return $pkg;
}

sub is_valid_pkg {
    my $self = shift;

    return $self->pkg =~ /\A\w+(?:::\w+)*(?:::)?\z/x;
}

# Last component of file: Bar.pm for a package, Bar for a namespace
sub basename {
    my $self = shift;

    return path( $self->file )->basename;
}

sub exists {    ## no critic (ProhibitBuiltinHomonyms) a method, so never confused with the builtin
    my $self = shift;

    return 0 if !$self->is_valid_pkg;

    my $target = App::perlc->instance->repository_path->child( $self->file );

    return $self->is_namespace ? $target->is_dir : $target->is_file;
}

__PACKAGE__->meta->make_immutable;

1;

__END__
