package App::perlc::Plugin::EnvOverrideJson;

use strict;
use warnings;

use App::perlc::Util qw(lazy_pod2usage);

use parent 'App::perlc::Plugin';

sub new {
    my $class = shift;

    my $plugin = $class->SUPER::new;

    $plugin->{overrides_of_each_json} = [];

    return $plugin;
}

# Decode and validate each json hash as added, so a bad option fails before
# generated script built, and the checked process needs no JSON::PP
sub add_config {
    my ( $self, $json ) = @_;

    push @{ $self->{overrides_of_each_json} }, _overrides_for_json($json);

    return $self->SUPER::add_config($json);
}

# Set %ENV before any package used
sub on_runtime_setup {
    my $self = shift;

    for my $overrides ( @{ $self->{overrides_of_each_json} } ) {
        for my $key ( sort keys %$overrides ) {
            if ( defined $overrides->{$key} ) {
                $ENV{$key} = $overrides->{$key};    ## no critic (RequireLocalizedPunctuationVars) the overrides are meant to last
            } else {
                delete $ENV{$key};
            }
        }
    }

    return;
}

# Env overrides of one json hash, validated: hash of key to string, number or
# undef.  JSON::PP loaded here, at build time only.
sub _overrides_for_json {
    my $json = shift;

    require JSON::PP;

    my $overrides = eval { JSON::PP::decode_json($json) };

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
