package MyCompileCheck::Plugin::EnvOverrideCmd;

use strict;
use warnings;

use MooseX::Singleton;
use Path::Tiny ();
use Pod::Usage qw(pod2usage);

# Circular, as MyCompileCheck also uses this package, but only needed at runtime
use MyCompileCheck ();

extends 'MyCompileCheck::Plugin::EnvOverrideJson';

use namespace::autoclean;

# Same as EnvOverrideJson, except each config is a shell command that prints
# the json hash.  The command runs from the repository directory, so a relative
# script path works whatever the cwd.  It runs both when the test script is
# built and again when the test script starts.

sub option {
    return '--env-override-cmd';
}

sub json_hash_requirement {
    return 'print a json hash';
}

sub json_for_config {
    my ( $self, $cmd ) = @_;

    my $cwd = Path::Tiny->cwd;

    chdir MyCompileCheck->instance->repository_path
        or pod2usage( -msg => "@{[ $self->option ]} unable to chdir to the repository: $!", -verbose => 0 );

    # Always use the shell, as qx{} skips it for commands without metacharacters
    my $json = do {
        open my $fh, '-|', '/bin/sh', '-c', $cmd
            or pod2usage( -msg => "@{[ $self->option ]} $cmd could not be run: $!", -verbose => 0 );
        my $output = do { local $/; <$fh> };
        close $fh;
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
