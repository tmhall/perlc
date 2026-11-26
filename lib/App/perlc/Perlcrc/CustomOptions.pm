package App::perlc::Perlcrc::CustomOptions;

use strict;
use warnings;

use Carp qw(confess);
use List::Util qw(
    any
    first
);
use Moose;

use App::perlc::CLI;
use App::perlc::Perlcrc::CustomOption;

use namespace::autoclean;

# Custom options saved in .perlcrc with perlc config add <name>: a list of
# App::perlc::Perlcrc::CustomOption, each name once, saved sorted by name:
#
#     -
#       default_cli:
#         ignore:
#           - Soap::
#       description: Skip the slow Soap modules
#       name: no-soap

has '_custom_options' => (
    is       => 'ro',
    init_arg => 'custom_options',
    isa      => 'ArrayRef[App::perlc::Perlcrc::CustomOption]',
    default  => sub { [] },
    traits   => ['Array'],
    handles  => { is_empty => 'is_empty', },
);

# Custom option names, sorted
sub names {
    my $self = shift;

    my @names = sort map { $_->name } @{ $self->_custom_options };

    return @names;
}

# Custom option $name, which must be saved
sub get {
    my ( $self, $name ) = @_;

    my $custom_option = ( first { $_->name eq $name } @{ $self->_custom_options } ) // confess("No custom option $name is saved");

    return $custom_option;
}

# True if custom option $name is saved
sub is_saved {
    my ( $self, $name ) = @_;

    my $is_saved = any { $_->name eq $name } @{ $self->_custom_options };

    return $is_saved;
}

# Save $custom_option, whose name must not be saved yet
sub add {
    my ( $self, $custom_option ) = @_;

    if ( $self->is_saved( $custom_option->name ) ) {
        confess "Custom option @{[ $custom_option->name ]} is already saved";
    }

    push @{ $self->_custom_options }, $custom_option;

    return;
}

# Forget custom option $name
sub remove {
    my ( $self, $name ) = @_;

    @{ $self->_custom_options } = grep { $_->name ne $name } @{ $self->_custom_options };

    return;
}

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

# Each custom option sorted by name, for .perlcrc: a list, though named
# TO_HASH like every class's
sub TO_HASH {
    my $self = shift;

    my @custom_options = map { $self->get($_)->TO_HASH } $self->names;

    return \@custom_options;
}

# Custom options TO_HASH saved as $list.  Errors name $field of .perlcrc at
# $path.  No conversion from the hash keyed by name saved before
sub FROM_HASH {
    my ( $class, $list, $path, $field ) = @_;

    if ( ref $list ne 'ARRAY' ) {
        die "$path must have $field as a yaml list, each custom option with its name\n";
    }

    my $custom_options = $class->new;

    for my $hash (@$list) {
        my $custom_option = App::perlc::Perlcrc::CustomOption->FROM_HASH( $hash, $path, $field );
        my $name          = $custom_option->name;

        if ( my $error = $class->name_error($name) ) {
            die "$path has $field $name, which $error\n";
        }

        if ( $custom_options->is_saved($name) ) {
            die "$path has $field $name more than once\n";
        }

        $custom_options->add($custom_option);
    }

    return $custom_options;
}

__PACKAGE__->meta->make_immutable;

1;

__END__
