package MyCompileCheck::CLI;

use strict;
use warnings;

use Pod::Usage qw(pod2usage);
use Moose;

with 'MooseX::Getopt';

use MyCompileCheck::Meta::Attribute::Trait::Plugin;

use namespace::autoclean;

has 'env_override_cmd' => (
    is            => 'ro',
    isa           => 'ArrayRef[Str]',
    default       => sub { [] },
    traits        => [qw(Getopt Plugin)],
    plugin_module => 'MyCompileCheck::Plugin::EnvOverrideCmd',
    cmd_flag      => 'env-override-cmd',
    documentation => 'A command that prints a json hash of key/value pairs to set in %ENV.',
);

has 'env_override_json' => (
    is            => 'ro',
    isa           => 'ArrayRef[Str]',
    default       => sub { [] },
    traits        => [qw(Getopt Plugin)],
    plugin_module => 'MyCompileCheck::Plugin::EnvOverrideJson',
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
    traits        => [qw(Getopt Plugin)],
    plugin_module => 'MyCompileCheck::Plugin::Verbose',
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

# The options that are implemented as plugins, sorted by name
sub plugin_attributes {
    my $self = shift;

    return
        sort { $a->name cmp $b->name }
        grep { $_->does('MyCompileCheck::Meta::Attribute::Trait::Plugin') }
        $self->meta->get_all_attributes;
}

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
