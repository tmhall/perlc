package MyCompileCheck::Meta::Attribute::Trait::Synonym;

use strict;
use warnings;

use Moose::Role;

use namespace::autoclean;

# Synonyms of a CLI option, for a user who reaches for a different word for
# it.  Add the trait after Getopt with traits => [qw(Getopt Synonym)] and name
# them with cmd_synonyms.  They are accepted as cmd_aliases, but are left out
# of --help, which shows only the cmd_aliases given to the attribute.
Moose::Util::meta_attribute_alias('Synonym');

has 'cmd_synonyms' => (
    is       => 'ro',
    isa      => 'ArrayRef[Str]',
    required => 1,
);

around 'cmd_aliases' => sub {
    my ( $orig, $self, @args ) = @_;

    return $self->$orig(@args) if @args;

    return [ @{ $self->$orig || [] }, @{ $self->cmd_synonyms } ];
};

around 'has_cmd_aliases' => sub { 1 };

1;

__END__
