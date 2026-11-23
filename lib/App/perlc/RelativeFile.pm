package App::perlc::RelativeFile;

use strict;
use warnings;

use Carp qw(confess);
use File::Basename ();
use File::Spec     ();

use App::perlc::Runtime;
use App::perlc::Util qw(
    lazy_pod2usage
    perl_file_to_pkg
    perl_pkg_to_file
);

# Existing file, dir, package or namespace in lib dir, from just one of:
#   value: as given to option, path or package guessed; bad one a usage error
#   file:  relative to lib dir (Foo/Bar.pm, or Foo/Bar for dir); bad one confesses
#   pkg:   Foo::Bar, or Foo::Bar:: for namespace; bad one confesses
# In a value, dirs keep a trailing "/", namespaces "::", so Foo/Bar/ is Foo::Bar::
#
# Other args:
#   option:       command line option, for error messages; required with value
#   is_namespace: with value, reads a package as a namespace
#
# Validated now, not on first use.
sub new {
    my ( $class, %args ) = @_;

    my $option       = delete $args{option};
    my $value        = delete $args{value};
    my $file         = delete $args{file};
    my $pkg          = delete $args{pkg};
    my $is_namespace = delete $args{is_namespace};

    confess "Unrecognized parameters: @{[ keys %args ]}" if keys %args;

    my $given_count = grep {defined} $value, $file, $pkg;

    confess 'one and only one value, file or pkg is required' if $given_count != 1;

    if ( defined $value ) {
        confess 'option is required with value' if !defined $option;

        # A "/" or ".pm" ending makes a path, else a package
        if ( $value =~ m{/|\.pm\z} ) {
            my $relative_path = File::Spec->canonpath($value);
            my $up_dir_count  = grep { $_ eq '..' } split m{/}, $relative_path;

            if ( File::Spec->file_name_is_absolute($relative_path) || $up_dir_count ) {
                lazy_pod2usage( -msg => "$option path must be relative to the lib directory: $value", -verbose => 0 );
            }

            # Any other path already a dir
            if ( $is_namespace && $value =~ /\.pm\z/ ) {
                lazy_pod2usage( -msg => "$option $value must be a namespace or directory, not a file", -verbose => 0 );
            }

            $pkg = perl_file_to_pkg($relative_path);
        } else {
            $pkg
                = $is_namespace
                ? $value =~ s/[:]*\z/::/r
                : $value;
        }
    }

    $pkg //= perl_file_to_pkg($file);

    my $relative_file = bless {
        option       => $option,
        value        => $value,
        pkg          => $pkg,
        file         => perl_pkg_to_file($pkg),     # Even if given, as ./Foo.pm is Foo.pm
        is_namespace => scalar( $pkg =~ /::\z/ ),
    }, $class;

    if ( !$relative_file->exists ) {
        my $lib_path = App::perlc::Runtime->lib_path;

        if ( defined $value ) {
            my $no_match_message = "$option $value does not match anything in $lib_path";

            # Package given, but only its namespace's dir exists: how to name that
            my $namespace_dir = $relative_file->file =~ s/\.pm\z//r;

            if ( $value !~ m{/|\.pm\z} && !$relative_file->is_namespace && -d "$lib_path/$namespace_dir" ) {
                $no_match_message .= "\nFor the namespace, use @{[ $relative_file->pkg ]}:: or $namespace_dir/";
            }

            lazy_pod2usage( -msg => $no_match_message, -verbose => 0 );
        }

        confess "pkg @{[ $relative_file->pkg ]} (file @{[ $relative_file->file ]}) does not match anything in $lib_path";
    }

    return $relative_file;
}

sub option {
    my $self = shift;

    return $self->{option};
}

# As given on the command line
sub value {
    my $self = shift;

    return $self->{value};
}

sub has_value {
    my $self = shift;

    return defined $self->{value};
}

# Foo::Bar, or Foo::Bar:: for a namespace
sub pkg {
    my $self = shift;

    return $self->{pkg};
}

# Foo/Bar.pm, or Foo/Bar for a namespace; always from pkg
sub file {
    my $self = shift;

    return $self->{file};
}

sub is_namespace {
    my $self = shift;

    return $self->{is_namespace};
}

sub is_valid_pkg {
    my $self = shift;

    return $self->pkg =~ /\A\w+(?:::\w+)*(?:::)?\z/x;
}

# Last component of file: Bar.pm for a package, Bar for a namespace
sub basename {
    my $self = shift;

    my $basename = File::Basename::basename( $self->file );

    return $basename;
}

# All but last component of file: Foo for Foo/Bar.pm and Foo/Bar, . for Foo.pm
sub dirname {
    my $self = shift;

    my $dirname = File::Basename::dirname( $self->file );

    return $dirname;
}

# App::perlc::RelativeFile of each namespace holding it, outermost first: Foo::
# and Foo::Bar:: for Foo::Bar::Baz and for Foo::Bar::Baz::
sub namespaces {
    my $self = shift;

    my @names = split /::/, $self->pkg;

    my @namespaces = map { __PACKAGE__->new( pkg => join( '::', @names[ 0 .. $_ ] ) . '::' ) } 0 .. $#names - 1;

    return @namespaces;
}

# True for itself, or anything beneath this namespace: Foo:: subsumes Foo::Bar,
# not Foo
sub subsumes {
    my ( $self, $relative_file ) = @_;

    my $pkg = $self->pkg;

    my $subsumes
        = $self->is_namespace
        ? index( $relative_file->pkg, $pkg ) == 0
        : $relative_file->pkg eq $pkg;

    return $subsumes;
}

sub exists {    ## no critic (ProhibitBuiltinHomonyms) a method, so never confused with the builtin
    my $self = shift;

    return 0 if !$self->is_valid_pkg;

    my $target = App::perlc::Runtime->lib_path . '/' . $self->file;

    my $exists = $self->is_namespace ? -d $target : -f $target;

    return $exists;
}

1;

__END__
