package App::perlc::Plugin::EnvOverrideCmd;

use strict;
use warnings;

use Path::Tiny ();

use App::perlc::Runtime;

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

    my $cwd = Path::Tiny->cwd;

    if ( !chdir App::perlc::Runtime->lib_path ) {
        require Pod::Usage;
        Pod::Usage::pod2usage( -msg => "@{[ $self->option ]} unable to chdir to the lib directory: $!", -verbose => 0 );
    }

    # Always the shell: qx{} skips it for commands without metacharacters
    my $json = do {
        my $fh;

        if ( !open $fh, '-|', '/bin/sh', '-c', $cmd ) {
            require Pod::Usage;
            Pod::Usage::pod2usage( -msg => "@{[ $self->option ]} $cmd could not be run: $!", -verbose => 0 );
        }

        my $output = do { local $/ = undef; <$fh> };
        close $fh;    ## no critic (RequireCheckedClose) a failed command is reported from $? below
        $output;
    };
    my $status = $?;

    chdir $cwd;

    if ($status) {
        my $reason = $status & 127 ? "died with signal @{[ $status & 127 ]}" : "exited with status @{[ $status >> 8 ]}";

        require Pod::Usage;
        Pod::Usage::pod2usage( -msg => "@{[ $self->option ]} $cmd $reason", -verbose => 0 );
    }

    return $json;
}

1;

__END__
