package App::perlc::Plugin::EnvOverrideJson;

use strict;
use warnings;

use JSON::PP qw(decode_json);

use App::perlc::Util qw(lazy_pod2usage);

use parent 'App::perlc::Plugin';

# Validate each json hash as added, so a bad option fails before test script built
sub add_config {
    my ( $self, $json ) = @_;

    _overrides_for_json($json);

    return $self->SUPER::add_config($json);
}

# Set %ENV before any package used
sub on_setup {
    my $self = shift;

    # Merged json hashes; undef value deletes key.  Repeated key: later config wins
    my %overrides = map { %{ _overrides_for_json($_) } } @{ $self->config };

    for my $key ( sort keys %overrides ) {
        if ( defined $overrides{$key} ) {
            $ENV{$key} = $overrides{$key};    ## no critic (RequireLocalizedPunctuationVars) the overrides are meant to last
        } else {
            delete $ENV{$key};
        }
    }

    return;
}

# Env overrides of one json hash, validated
sub _overrides_for_json {
    my $json = shift;

    my $overrides = eval { decode_json($json) };

    if ( ref $overrides ne 'HASH' ) {
        lazy_pod2usage( -msg => "--env-override-json $json must be a json hash", -verbose => 0 );
    }

    for my $key ( sort keys %$overrides ) {
        if ( ref $overrides->{$key} ) {
            lazy_pod2usage( -msg => "--env-override-json $key must be a string, number, or null", -verbose => 0 );
        }
    }

    return $overrides;
}

1;

__END__
