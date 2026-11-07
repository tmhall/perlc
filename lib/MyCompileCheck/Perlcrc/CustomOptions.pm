package MyCompileCheck::Perlcrc::CustomOptions;

use strict;
use warnings;

use Carp qw(confess);
use Moose;
use Pod::Usage qw(pod2usage);

use MyCompileCheck::CLI;
use MyCompileCheck::Perlcrc::ConfigOption;

use namespace::autoclean;

# The config options saved in the .perlcrc with --config-add --config-option,
# each a MyCompileCheck::Perlcrc::ConfigOption keyed by the name of its custom
# command line option, which applies it when given:
#
#     no-soap:
#       description: Skip the slow Soap modules
#       default:
#         ignore:
#           - Soap::

has '_config_option' => (
    is       => 'ro',
    init_arg => 'config_option',
    isa      => 'HashRef[MyCompileCheck::Perlcrc::ConfigOption]',
    default  => sub { {} },
    traits   => ['Hash'],
    handles  => {
        is_saved => 'exists',
        is_empty => 'is_empty',
        set      => 'set',
        delete   => 'delete',
    },
);

# The names of the config options, sorted
sub names {
    my $self = shift;

    my @names = sort keys %{ $self->_config_option };

    return @names;
}

# The config option $name, which must be saved
sub get {
    my ( $self, $name ) = @_;

    return $self->_config_option->{$name} // confess("No config option $name is saved");
}

# Why $name cannot be used as a custom command line option, if it cannot.  It
# must not be any option that Getopt::Long already recognizes, including as an
# abbreviation, as those are parsed before the custom options.
sub name_error {
    my ( $class, $name ) = @_;

    if ( $name !~ /\A[a-zA-Z0-9][\w-]*\z/ ) {
        return 'may only contain letters, numbers, underscores, and dashes, and must not start with a dash or underscore';
    }

    if ( my ($builtin) = grep { 0 == index lc $_, lc $name } MyCompileCheck::CLI->getopt_names ) {
        return "conflicts with the existing --$builtin";
    }

    return;
}

# Each config option keyed by its name, for the .perlcrc
sub TO_HASH {
    my $self = shift;

    return { map { $_ => $self->get($_)->TO_HASH } $self->names };
}

# The config options saved as $hash by TO_HASH.  Errors name the $field of the
# .perlcrc at $path.
sub FROM_HASH {
    my ( $class, $hash, $path, $field ) = @_;

    if ( ref $hash ne 'HASH' ) {
        pod2usage( -msg => "$path must have $field as a yaml hash", -verbose => 0 );
    }

    my %config_option;

    for my $name ( sort keys %$hash ) {
        if ( my $error = $class->name_error($name) ) {
            pod2usage( -msg => "$path has $field $name, which $error", -verbose => 0 );
        }

        $config_option{$name} = MyCompileCheck::Perlcrc::ConfigOption->FROM_HASH( $hash->{$name}, $path, "$field $name" );
    }

    return $class->new( config_option => \%config_option );
}

__PACKAGE__->meta->make_immutable;

1;

__END__
