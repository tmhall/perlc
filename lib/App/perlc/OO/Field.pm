package App::perlc::OO::Field;

use strict;
use warnings;

use Carp qw(confess);

# One field of a class built on App::perlc::OO::Object.  Its value is kept in
# the object's hash, under the field's name.

# default: a value, or a sub given the object that returns one, called when the
# field is first read.  required: new dies without it.  writable: the accessor
# sets it too.
sub new {
    my ( $class, %args ) = @_;

    my $name        = delete $args{name} or confess 'name is required';
    my $has_default = exists $args{default};
    my $default     = delete $args{default};
    my $is_required = delete $args{required};
    my $is_writable = delete $args{writable};

    confess "Unrecognized parameters: @{[ sort keys %args ]}" if keys %args;

    # Else every object shares, and changes, the same one
    if ( ref $default && ref $default ne 'CODE' ) {
        confess "default of $name is a reference: use a sub that returns one";
    }

    my $self = bless {
        name        => $name,
        has_default => $has_default,
        default     => $default,
        is_required => $is_required,
        is_writable => $is_writable,
    }, $class;

    return $self;
}

sub name {
    my $self = shift;

    return $self->{name};
}

sub is_required {
    my $self = shift;

    return $self->{is_required};
}

sub is_writable {
    my $self = shift;

    return $self->{is_writable};
}

# Fills in the default on first read; undef if none
sub get_value {
    my ( $self, $object ) = @_;

    if ( $self->{has_default} && !$self->has_value($object) ) {
        my $default = $self->{default};
        my $value   = ref $default ? $default->($object) : $default;

        $self->set_value( $object, $value );
    }

    return $object->{ $self->name };
}

# Read-only fields too: only the accessor refuses those
sub set_value {
    my ( $self, $object, $value ) = @_;

    $object->{ $self->name } = $value;

    return;
}

# True once set, or read with a default
sub has_value {
    my ( $self, $object ) = @_;

    return exists $object->{ $self->name };
}

# As if never set, so a default applies again
sub clear_value {
    my ( $self, $object ) = @_;

    delete $object->{ $self->name };

    return;
}

1;

__END__
