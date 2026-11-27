package App::perlc::Perlcrc::CustomOption;

use strict;
use warnings;

use List::Util qw(any);
use Moose;

use App::perlc::CLI;
use App::perlc::Util qw(whole_word_regex);

use namespace::autoclean;

# Custom option saved in .perlcrc with perlc config add <name>; defaults
# merged only when it is given.  Saved as one of the list of custom options:
#
#     default_cli:
#       ignore:
#         - Soap::
#     description: Skip the slow Soap modules
#     name: no-soap
#
# Given a value_token, it takes a value, filled in for the token wherever the
# defaults' strings hold it as a whole word; given as --db=DATABASE:
#
#     default_cli:
#       plugin:
#         - My::Setup=DATABASE
#     description: Check against this database
#     name: db
#     value_token: DATABASE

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

# All-caps word the defaults hold for the value it takes; undef when it takes
# no value.  Set only when created: changing it is delete and add
has 'value_token' => (
    is  => 'ro',
    isa => 'Maybe[Str]',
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

    if ( my ($builtin) = grep { 0 == index lc $_, lc $name } App::perlc::CLI->meta->getopt_names ) {
        return "conflicts with the existing --$builtin";
    }

    # perlc --config would read as perlc config
    if ( lc $name eq 'config' ) {
        return 'conflicts with the perlc config subcommand';
    }

    return;
}

# As given on the command line, without dashes: db=DATABASE when it takes a
# value, else db
sub flag {
    my $self = shift;

    my $flag = $self->name;
    $flag .= '=' . $self->value_token if defined $self->value_token;

    return $flag;
}

# Why $value_token can't be a value token, if so
sub value_token_error {
    my ( $class, $value_token ) = @_;

    return if $value_token =~ /\A[A-Z][A-Z0-9_]*\z/x;

    return 'must be an all-caps word, such as VALUE';
}

# Regex matching its value token as a whole word; it must take a value
sub value_token_regex {
    my $self = shift;

    my $value_token_regex = whole_word_regex( $self->value_token );

    return $value_token_regex;
}

# True if any of the defaults' strings holds the value token
sub uses_value_token {
    my $self = shift;

    my $value_token_regex = $self->value_token_regex;
    my $uses_value_token  = any {/$value_token_regex/} map { ref eq 'ARRAY' ? @$_ : $_ } values %{ $self->default_cli->TO_HASH };

    return $uses_value_token;
}

# Savable CLI object of defaults, the value token in each string replaced with
# $value; the defaults themselves when no value token
sub default_cli_for_value {
    my ( $self, $value ) = @_;

    return $self->default_cli if !defined $self->value_token;

    my $value_token_regex = $self->value_token_regex;
    my $default_hash      = $self->default_cli->TO_HASH;

    my %filled_in;

    for my $name ( keys %$default_hash ) {
        my $default = $default_hash->{$name};

        $filled_in{$name}
            = ref $default eq 'ARRAY'
            ? [ map {s/$value_token_regex/$value/gr} @$default ]
            : $default =~ s/$value_token_regex/$value/gr;
    }

    my $default_cli_for_value = App::perlc::CLI->new( %filled_in, is_savable => 1 );

    return $default_cli_for_value;
}

# Fields, for .perlcrc; empty default left out, loaded as empty by FROM_HASH
sub TO_HASH {
    my $self = shift;

    my %hash = (
        name        => $self->name,
        description => $self->description,
    );

    $hash{value_token} = $self->value_token if defined $self->value_token;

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

    my $value_token = $hash->{value_token};

    if ( defined $value_token ) {
        if ( ref \$value_token ne 'SCALAR' ) {
            die "$path must have $field_with_name value_token as a string\n";
        }

        if ( my $error = $class->value_token_error($value_token) ) {
            die "$path has $field_with_name value_token $value_token, which $error\n";
        }
    }

    return $class->new(
        name        => $name,
        description => $description,
        value_token => $value_token,
        default_cli => App::perlc::CLI->FROM_HASH( $hash->{default_cli} // {}, $path, "$field_with_name default_cli" ),
    );
}

__PACKAGE__->meta->make_immutable;

1;

__END__
