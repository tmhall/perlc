package MyCompileCheck::Perlcrc::ConfigOption;

use strict;
use warnings;

use Moose;
use Pod::Usage qw(pod2usage);

use MyCompileCheck::CLI;

use namespace::autoclean;

# A config option saved in the .perlcrc with --config-add --config-option,
# whose defaults are merged only when its custom option is given on the
# command line.  It is saved under its name, which is the custom option, so
# the name is held by MyCompileCheck::Perlcrc::CustomOptions rather than here:
#
#     description: Skip the slow Soap modules
#     default:
#       ignore:
#         - Soap::

# Listed with the custom option by --help and --config-list
has 'description' => (
    is       => 'rw',
    isa      => 'Str',
    required => 1,
);

# The savable CLI object of the defaults, merged when the option is given
has 'default' => (
    is      => 'ro',
    isa     => 'MyCompileCheck::CLI',
    default => sub { MyCompileCheck::CLI->new( is_savable => 1 ) },
);

# The fields, for the .perlcrc
sub TO_HASH {
    my $self = shift;

    return {
        description => $self->description,
        default     => $self->default->TO_HASH,
    };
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
        default     => MyCompileCheck::CLI->FROM_HASH( $hash->{default} // {}, $path, "$field default" ),
    );
}

__PACKAGE__->meta->make_immutable;

1;

__END__
