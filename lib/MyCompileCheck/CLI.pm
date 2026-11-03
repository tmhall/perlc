package MyCompileCheck::CLI;

use strict;
use warnings;

use Pod::Usage qw(pod2usage);
use Moose;

with 'MooseX::Getopt';

use namespace::autoclean;

has 'env_override_cmd' => (
    is            => 'ro',
    isa           => 'ArrayRef[Str]',
    default       => sub { [] },
    traits        => ['Getopt'],
    cmd_flag      => 'env-override-cmd',
    documentation => 'A command that prints a json hash of key/value pairs to set in %ENV.',
);

has 'env_override_json' => (
    is            => 'ro',
    isa           => 'ArrayRef[Str]',
    default       => sub { [] },
    traits        => ['Getopt'],
    cmd_flag      => 'env-override-json',
    documentation => 'A json hash of key/value pairs to set in %ENV.',
);

has 'ignore' => (
    is            => 'ro',
    isa           => 'ArrayRef[Str]',
    default       => sub { [] },
    traits        => ['Getopt'],
    documentation => 'Ignore the specified file, directory, package, or namespace.',
);

has 'name' => (
    is            => 'ro',
    isa           => 'Str',
    traits        => ['Getopt'],
    documentation => 'Suffix for the generated script that is compile checked.',
);

has 'plugin' => (
    is            => 'ro',
    isa           => 'ArrayRef[Str]',
    default       => sub { [] },
    traits        => ['Getopt'],
    documentation => 'Add a Plugin to the compile check script, as Module=Optional String Configuration.',
);

has 'repository' => (
    is            => 'ro',
    isa           => 'Str',
    traits        => ['Getopt'],
    cmd_aliases   => [qw(lib dir)],
    documentation => 'The lib directory to compile check.',
);

has 'test_script' => (
    is            => 'ro',
    isa           => 'Bool',
    default       => 0,
    traits        => ['Getopt'],
    cmd_flag      => 'test-script',
    documentation => 'Print the fully qualified path of the generated test script.',
);

has 'verbose' => (
    is            => 'ro',
    isa           => 'Bool',
    default       => 0,
    traits        => ['Getopt'],
    cmd_aliases   => [qw(v)],
    documentation => 'Print each package name as it is compile checked.',
);

has 'man' => (
    is            => 'ro',
    isa           => 'Bool',
    default       => 0,
    traits        => ['Getopt'],
    documentation => 'Print the full documentation.',
);

# Show the calling script's full POD for --man, before any other option is acted on
sub BUILD {
    my $self = shift;

    pod2usage( -verbose => 2, -exitval => 0 ) if $self->man;
}

# Show the calling script's POD for --help, instead of the generated usage
sub print_usage_text {
    my $self = shift;

    pod2usage( -verbose => 1, -exitval => 0 );
}

1;

__END__
