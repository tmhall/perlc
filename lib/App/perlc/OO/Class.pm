package App::perlc::OO::Class;

use strict;
use warnings;

use Carp qw(confess);

use App::perlc::OO::Field;

# One class built on App::perlc::OO::Object, as its meta returns: its name and
# its fields

sub new {
    my ( $class, %args ) = @_;

    my $name = delete $args{name} or confess 'name is required';

    confess "Unrecognized parameters: @{[ sort keys %args ]}" if keys %args;

    my $self = bless {
        name   => $name,
        fields => [],
    }, $class;

    return $self;
}

sub name {
    my $self = shift;

    return $self->{name};
}

# Add a field, as App::perlc::OO::Field->new takes it, and its accessor
sub add_field {
    my ( $self, %spec ) = @_;

    my $field = App::perlc::OO::Field->new(%spec);
    my $name  = $field->name;

    # Else a field silently replaces new, or a method written by hand
    if ( $self->name->can($name) ) {
        confess "@{[ $self->name ]} already has a method $name";
    }

    push @{ $self->{fields} }, $field;

    my $accessor = sub {
        my ( $object, @new_value ) = @_;

        if (@new_value) {
            confess "$name is read-only" if !$field->is_writable;

            $field->set_value( $object, @new_value );
        }

        return $field->get_value($object);
    };

    {
        no strict 'refs';    ## no critic (ProhibitNoStrict) to install the accessor by name

        *{ $self->name . "::$name" } = $accessor;
    }

    return;
}

# In the order declared
sub fields {
    my $self = shift;

    return @{ $self->{fields} };
}

# Undef if no field of that name
sub field_by_name {
    my ( $self, $name ) = @_;

    my ($field) = grep { $_->name eq $name } $self->fields;

    return $field;
}

1;

__END__
