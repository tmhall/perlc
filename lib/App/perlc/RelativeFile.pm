package App::perlc::RelativeFile;

use strict;
use warnings;

use Carp qw(confess);
use List::Util qw(any);
use Moose;
use Path::Tiny qw(path);
use Pod::Usage qw(pod2usage);

# Circular: App::perlc also uses this package; only needed at runtime
use App::perlc ();
use App::perlc::Util qw(
    perl_file_to_pkg
    perl_pkg_to_file
);

use namespace::autoclean;

# Existing file, dir, package or namespace in lib dir, from just one of:
#   value: as given to option, path or package guessed; bad one a usage error
#   file:  relative to lib dir (Foo/Bar.pm, or Foo/Bar for dir); bad one confesses
#   pkg:   Foo::Bar, or Foo::Bar:: for namespace; bad one confesses
# In a value, dirs keep a trailing "/", namespaces "::", so Foo/Bar/ is Foo::Bar::

# Command line option, for error messages; required with value
has 'option' => (
    is  => 'ro',
    isa => 'Str',
);

# As given on the command line
has 'value' => (
    is        => 'ro',
    isa       => 'Str',
    predicate => 'has_value',
);

# Foo::Bar, or Foo::Bar:: for a namespace
has 'pkg' => (
    is       => 'ro',
    isa      => 'Str',
    required => 1,
);

# Foo/Bar.pm, or Foo/Bar for a namespace; always from pkg
has 'file' => (
    is       => 'ro',
    isa      => 'Str',
    required => 1,
);

# Given with value, reads a package as a namespace; else from pkg
has 'is_namespace' => (
    is       => 'ro',
    isa      => 'Bool',
    required => 1,
);

# value, file or pkg made into pkg and file; is_namespace from pkg
around 'BUILDARGS' => sub {
    my ( $orig, $class, %args ) = @_;

    my @given = grep { defined $args{$_} } qw(value file pkg);

    confess 'value, file or pkg is required'                                              if !@given;
    confess "only one of value, file and pkg may be given, got: @{[ join ', ', @given ]}" if @given > 1;

    if ( defined $args{value} ) {
        my $option = $args{option} // confess 'option is required with value';
        my $value  = $args{value};

        # A "/" or ".pm" ending makes a path, else a package
        if ( $value =~ m{/|\.pm\z} ) {
            my $relative_path = path($value);

            if ( $relative_path->is_absolute || any { $_ eq '..' } split m{/}, $relative_path ) {
                pod2usage( -msg => "$option path must be relative to the lib directory: $value", -verbose => 0 );
            }

            # Any other path already a dir
            if ( $args{is_namespace} && $value =~ /\.pm\z/ ) {
                pod2usage( -msg => "$option $value must be a namespace or directory, not a file", -verbose => 0 );
            }

            $args{pkg} = perl_file_to_pkg( $relative_path->stringify );
        } else {
            $args{pkg}
                = $args{is_namespace}
                ? $value =~ s/[:]*\z/::/r
                : $value;
        }
    }

    $args{pkg} //= perl_file_to_pkg( $args{file} );
    $args{file} = perl_pkg_to_file( $args{pkg} );    # Even if given, as ./Foo.pm is Foo.pm

    $args{is_namespace} = $args{pkg} =~ /::\z/;

    return $class->$orig(%args);
};

# Validate now, not on first use
sub BUILD {
    my $self = shift;

    if ( !$self->exists ) {
        my $lib_path = App::perlc->instance->lib_path;

        if ( $self->has_value ) {
            my $no_match_message = "@{[ $self->option ]} @{[ $self->value ]} does not match anything in $lib_path";

            # Package given, but only its namespace's dir exists: how to name that
            my $namespace_dir = $self->file =~ s/\.pm\z//r;

            if ( $self->value !~ m{/|\.pm\z} && !$self->is_namespace && $lib_path->child($namespace_dir)->is_dir ) {
                $no_match_message .= "\nFor the namespace, use @{[ $self->pkg ]}:: or $namespace_dir/";
            }

            pod2usage( -msg => $no_match_message, -verbose => 0 );
        }

        confess "pkg @{[ $self->pkg ]} (file @{[ $self->file ]}) does not match anything in $lib_path";
    }

    return;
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

    my $target = App::perlc->instance->lib_path->child( $self->file );

    return $self->is_namespace ? $target->is_dir : $target->is_file;
}

__PACKAGE__->meta->make_immutable;

1;

__END__
