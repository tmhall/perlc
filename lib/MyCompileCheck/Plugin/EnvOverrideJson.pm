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
    my ( $orig, $self, $config ) = @_;

    my $json      = $self->json_for_config($config);
    my $overrides = eval { decode_json($json) };

    if ( ref $overrides ne 'HASH' ) {
        pod2usage( -msg => "@{[ $self->option ]} $config must @{[ $self->json_hash_requirement ]}", -verbose => 0 );
    }

    for my $key ( sort keys %$overrides ) {
        my $value = $overrides->{$key};

        if ( ref $value ) {
            pod2usage(
                -msg     => "@{[ $self->option ]} $key must be a string, number, or null",
                -verbose => 0,
            );
        }

        $self->env_overrides->{$key} = $value;
    }

    return $self->$orig($config);
};

# The command line option, used in error messages
sub option {
    return '--env-override-json';
}

# What the config must be, used in error messages
sub json_hash_requirement {
    return 'be a json hash';
}

# The config is the json hash itself
sub json_for_config {
    my ( $self, $config ) = @_;

    return $config;
}

# Set %ENV before any package is used
sub on_setup {
    my $self = shift;

    my $overrides = $self->env_overrides;

    for my $key ( sort keys %$overrides ) {
        if ( defined $overrides->{$key} ) {
            $ENV{$key} = $overrides->{$key};    ## no critic (RequireLocalizedPunctuationVars) the overrides are meant to last
        } else {
            delete $ENV{$key};
        }
    }

    return;
}

1;

__END__
