package MyCompileCheck::CLI;

use strict;
use warnings;

use Pod::Usage qw(pod2usage);
use Moose;

with 'MooseX::Getopt';

use namespace::autoclean;

has 'repository' => (
    is            => 'ro',
    isa           => 'Str',
    traits        => ['Getopt'],
    cmd_aliases   => [qw(lib dir)],
    documentation => 'The lib directory to compile check.',
);

has 'verbose' => (
    is            => 'ro',
    isa           => 'Bool',
    default       => 0,
    traits        => ['Getopt'],
    cmd_aliases   => [qw(v)],
    documentation => 'Print each package name as it is compile checked.',
);

# Show the calling script's POD for --help, instead of the generated usage
sub print_usage_text {
    my $self = shift;

    pod2usage( -verbose => 1, -exitval => 0 );
}

1;

__END__
