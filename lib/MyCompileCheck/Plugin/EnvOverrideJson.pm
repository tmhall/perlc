package MyCompileCheck::Plugin::EnvOverrideJson;

use strict;
use warnings;

use JSON::PP qw(decode_json);
use MooseX::Singleton;
use Pod::Usage qw(pod2usage);

with 'MyCompileCheck::Plugin';

use namespace::autoclean;

# Merged json hashes, where an undef value deletes the key.  Later config wins
# when the same key is given more than once.
has 'env_overrides' => (
    is      => 'ro',
    default => sub { {} },
);

# Validate as each json hash is added, so a bad option fails before the test script is built
around 'add_config' => sub {
    my ( $orig, $self, $json ) = @_;

    my $overrides = eval { decode_json($json) };

    if ( ref $overrides ne 'HASH' ) {
        pod2usage( -msg => "--env-override-json $json must be a json hash", -verbose => 0 );
    }

    for my $key ( sort keys %$overrides ) {
        my $value = $overrides->{$key};

        if ( ref $value ) {
            pod2usage(
                -msg     => "--env-override-json $key must be a string, number, or null",
                -verbose => 0,
            );
        }

        $self->env_overrides->{$key} = $value;
    }

    return $self->$orig($json);
};

# Set %ENV before any package is used
sub on_setup {
    my $self = shift;

    my $overrides = $self->env_overrides;

    for my $key ( sort keys %$overrides ) {
        if ( defined $overrides->{$key} ) {
            $ENV{$key} = $overrides->{$key};
        } else {
            delete $ENV{$key};
        }
    }

    return;
}

1;

__END__
