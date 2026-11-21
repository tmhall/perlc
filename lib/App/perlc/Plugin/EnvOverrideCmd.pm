package App::perlc::Plugin::EnvOverrideCmd;

use strict;
use warnings;

use App::perlc::Runtime;
use App::perlc::Util qw(
    cmd_output
    lazy_pod2usage
);

use parent 'App::perlc::Plugin::EnvOverrideJson';

# As EnvOverrideJson, but each config a shell command printing the json hash.
# Runs from lib dir, so a relative script path works from any cwd; runs when
# test script built and again when it starts.

sub option {
    return '--env-override-cmd';
}

sub json_hash_requirement {
    return 'print a json hash';
}

sub json_for_config {
    my ( $self, $cmd ) = @_;

    my $json = eval { cmd_output( cmd => $cmd, working_dir => App::perlc::Runtime->lib_path ) }
        // lazy_pod2usage( -msg => "@{[ $self->option ]} $@" =~ s/\n\z//r, -verbose => 0 );

    return $json;
}

1;

__END__
