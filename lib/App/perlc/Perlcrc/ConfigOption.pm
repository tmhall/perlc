package App::perlc::Perlcrc::ConfigOption;

use strict;
use warnings;

use Moose;

use App::perlc::CLI;

use namespace::autoclean;

# Config option saved in .perlcrc with --config-add --config-option; defaults
# merged only when its custom option is given.  Saved under its name, the
# custom option, so App::perlc::Perlcrc::CustomOptions holds the name, not this:
#
#     description: Skip the slow Soap modules
#     default_cli:
#       ignore:
#         - Soap::

# Listed with custom option by --help and --config-list
has 'description' => (
    is       => 'rw',
    isa      => 'Str',
    required => 1,
);

# Savable CLI object of defaults, merged when option given
has 'default_cli' => (
    is      => 'ro',
    isa     => 'App::perlc::CLI',
    default => sub { App::perlc::CLI->new( is_savable => 1 ) },
);

# Fields, for .perlcrc; empty default left out, loaded as empty by FROM_HASH
sub TO_HASH {
    my $self = shift;

    my %hash = ( description => $self->description );

    my $default_cli = $self->default_cli->TO_HASH;
    $hash{default_cli} = $default_cli if %$default_cli;

    return \%hash;
}

# Config option TO_HASH saved as $hash.  Errors name $field of .perlcrc at $path
sub FROM_HASH {
    my ( $class, $hash, $path, $field ) = @_;

    if ( ref $hash ne 'HASH' ) {
        die "$path must have $field as a yaml hash\n";
    }

    # Every attribute is saved
    my %is_field = map { $_->name => 1 } $class->meta->get_all_attributes;

    if ( my @unknown = grep { !$is_field{$_} } sort keys %$hash ) {
        die "$path has $field with unknown fields: @unknown\n";
    }

    my $description = $hash->{description};

    if ( !defined $description || ref \$description ne 'SCALAR' ) {
        die "$path must have $field description as a string\n";
    }

    return $class->new(
        description => $description,
        default_cli => App::perlc::CLI->FROM_HASH( $hash->{default_cli} // {}, $path, "$field default_cli" ),
    );
}

__PACKAGE__->meta->make_immutable;

1;

__END__
