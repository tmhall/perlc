package App::perlc::Plugin::EnvOverrideCmd;

use strict;
use warnings;

use MooseX::Singleton;
use Path::Tiny ();
use Pod::Usage qw(pod2usage);

# Circular: App::perlc also uses this package; only needed at runtime
use App::perlc ();

extends 'App::perlc::Plugin::EnvOverrideJson';

use namespace::autoclean;

# As EnvOverrideJson, but each config a shell command printing the json hash.
# Runs from repo dir, so a relative script path works from any cwd; runs when
# test script built and again when it starts.

sub option {
    return '--env-override-cmd';
}

sub json_hash_requirement {
    return 'print a json hash';
}

sub json_for_config {
    my ( $self, $cmd ) = @_;

    my $cwd = Path::Tiny->cwd;

    chdir App::perlc->instance->repository_path
        or pod2usage( -msg => "@{[ $self->option ]} unable to chdir to the repository: $!", -verbose => 0 );

    # Always the shell: qx{} skips it for commands without metacharacters
    my $json = do {
        open my $fh, '-|', '/bin/sh', '-c', $cmd
            or pod2usage( -msg => "@{[ $self->option ]} $cmd could not be run: $!", -verbose => 0 );
        my $output = do { local $/ = undef; <$fh> };
        close $fh;    ## no critic (RequireCheckedClose) a failed command is reported from $? below
        $output;
    };
    my $status = $?;

    chdir $cwd;

    if ($status) {
        my $reason = $status & 127 ? "died with signal @{[ $status & 127 ]}" : "exited with status @{[ $status >> 8 ]}";

        pod2usage( -msg => "@{[ $self->option ]} $cmd $reason", -verbose => 0 );
    }

    return $json;
}

1;

__END__
