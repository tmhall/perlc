package App::perlc::Perlcrc::CustomOption;

use strict;
use warnings;

use Moose;

use App::perlc::CLI;

use namespace::autoclean;

# Custom option saved in .perlcrc with perlc config add <name>; defaults
# merged only when it is given.  Saved as one of the list of custom options:
#
#     default_cli:
#       ignore:
#         - Soap::
#     description: Skip the slow Soap modules
#     name: no-soap

# Given on the command line as --<name>; checked by name_error, and kept once
# by App::perlc::Perlcrc::CustomOptions
has 'name' => (
    is       => 'ro',
    isa      => 'Str',
    required => 1,
);

# Listed with custom option by --help and perlc config list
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

# Why $name can't be a custom option, if so: no option Getopt::Long recognizes,
# even abbreviated, as those are parsed first
sub name_error {
    my ( $class, $name ) = @_;

    if ( $name !~ /\A[a-zA-Z0-9][\w-]*\z/x ) {
        return 'may only contain letters, numbers, underscores, and dashes, and must not start with a dash or underscore';
    }

    if ( my ($builtin) = grep { 0 == index lc $_, lc $name } App::perlc::CLI->getopt_names ) {
        return "conflicts with the existing --$builtin";
    }

    # perlc --config would read as perlc config
    if ( lc $name eq 'config' ) {
        return 'conflicts with the perlc config subcommand';
    }

    return;
}

# Fields, for .perlcrc; empty default left out, loaded as empty by FROM_HASH
sub TO_HASH {
    my $self = shift;

    my %hash = (
        name        => $self->name,
        description => $self->description,
    );

    my $default_cli = $self->default_cli->TO_HASH;
    $hash{default_cli} = $default_cli if %$default_cli;

    return \%hash;
}

# Custom option TO_HASH saved as $hash, one of $field of .perlcrc at $path,
# which errors name
sub FROM_HASH {
    my ( $class, $hash, $path, $field ) = @_;

    if ( ref $hash ne 'HASH' ) {
        die "$path must have each of $field as a yaml hash\n";
    }

    my $name = $hash->{name};

    if ( !defined $name || ref \$name ne 'SCALAR' ) {
        die "$path must have each of $field with a name as a string\n";
    }

    if ( my $error = $class->name_error($name) ) {
        die "$path has $field $name, which $error\n";
    }

    my $field_with_name = "$field $name";

    # Every attribute is saved
    my %is_field = map { $_->name => 1 } $class->meta->get_all_attributes;

    if ( my @unknown = grep { !$is_field{$_} } sort keys %$hash ) {
        die "$path has $field_with_name with unknown fields: @unknown\n";
    }

    my $description = $hash->{description};

    if ( !defined $description || ref \$description ne 'SCALAR' ) {
        die "$path must have $field_with_name description as a string\n";
    }

    return $class->new(
        name        => $name,
        description => $description,
        default_cli => App::perlc::CLI->FROM_HASH( $hash->{default_cli} // {}, $path, "$field_with_name default_cli" ),
    );
}

__PACKAGE__->meta->make_immutable;

1;

__END__
