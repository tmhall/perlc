package App::perlc::Plugin::EnvOverrideJson;

use strict;
use warnings;

use JSON::PP qw(decode_json);
use Pod::Usage qw(pod2usage);

use parent 'App::perlc::Plugin';

sub new {
    my $class = shift;

    my $plugin = $class->SUPER::new;

    # Merged json hashes; undef value deletes key.  Repeated key: later config wins
    $plugin->{env_overrides} = {};

    return $plugin;
}

# Validate each json hash as added, so a bad option fails before test script built
sub add_config {
    my ( $self, $config ) = @_;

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

        $self->{env_overrides}{$key} = $value;
    }

    return $self->SUPER::add_config($config);
}

# Command line option, for error messages
sub option {
    return '--env-override-json';
}

# What the config must be, for error messages
sub json_hash_requirement {
    return 'be a json hash';
}

# Config is the json hash itself
sub json_for_config {
    my ( $self, $config ) = @_;

    return $config;
}

# Set %ENV before any package used
sub on_setup {
    my $self = shift;

    my $overrides = $self->{env_overrides};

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
