package App::perlc::Perlcrc::ConfigOption;

use strict;
use warnings;

use Moose;
use Pod::Usage qw(pod2usage);

use App::perlc::CLI;

use namespace::autoclean;

# A config option saved in the .perlcrc with --config-add --config-option,
# whose defaults are merged only when its custom option is given on the
# command line.  It is saved under its name, which is the custom option, so
# the name is held by App::perlc::Perlcrc::CustomOptions rather than here:
#
#     description: Skip the slow Soap modules
#     default_cli:
#       ignore:
#         - Soap::

# Listed with the custom option by --help and --config-list
has 'description' => (
    is       => 'rw',
    isa      => 'Str',
    required => 1,
);

# The savable CLI object of the defaults, merged when the option is given
has 'default_cli' => (
    is      => 'ro',
    isa     => 'App::perlc::CLI',
    default => sub { App::perlc::CLI->new( is_savable => 1 ) },
);

# The fields, for the .perlcrc.  An empty default is left out, which
# FROM_HASH loads as empty.
sub TO_HASH {
    my $self = shift;

    my %hash = ( description => $self->description );

    my $default_cli = $self->default_cli->TO_HASH;
    $hash{default_cli} = $default_cli if %$default_cli;

    return \%hash;
}

# The config option saved as $hash by TO_HASH.  Errors name the $field of the
# .perlcrc at $path.
sub FROM_HASH {
    my ( $class, $hash, $path, $field ) = @_;

    if ( ref $hash ne 'HASH' ) {
        pod2usage( -msg => "$path must have $field as a yaml hash", -verbose => 0 );
    }

    # Every attribute is saved
    my %is_field = map { $_->name => 1 } $class->meta->get_all_attributes;

    if ( my @unknown = grep { !$is_field{$_} } sort keys %$hash ) {
        pod2usage( -msg => "$path has $field with unknown fields: @unknown", -verbose => 0 );
    }

    my $description = $hash->{description};

    if ( !defined $description || ref \$description ne 'SCALAR' ) {
        pod2usage( -msg => "$path must have $field description as a string", -verbose => 0 );
    }

    return $class->new(
        description => $description,
        default_cli => App::perlc::CLI->FROM_HASH( $hash->{default_cli} // {}, $path, "$field default_cli" ),
    );
}

__PACKAGE__->meta->make_immutable;

1;

__END__
