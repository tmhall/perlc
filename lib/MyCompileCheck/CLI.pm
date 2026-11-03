package MyCompileCheck::CLI;

use strict;
use warnings;

use Pod::Usage qw(pod2usage);
use Moose;

with 'MooseX::Getopt';

use MyCompileCheck::Meta::Attribute::Trait::Control;
use MyCompileCheck::Meta::Attribute::Trait::Plugin;
use MyCompileCheck::Meta::Attribute::Trait::Savable;
use MyCompileCheck::Util qw(shell_quote);

use namespace::autoclean;

# True for the defaults saved in the .perlcrc, which may only be given
# savable options, and which the command line takes precedence over
has 'is_savable' => (
    is      => 'ro',
    isa     => 'Bool',
    default => 0,
    traits  => ['NoGetopt'],
);

has 'config_add' => (
    is            => 'ro',
    isa           => 'Bool',
    default       => 0,
    traits        => [qw(Getopt Control)],
    cmd_flag      => 'config-add',
    documentation => 'Save the given options as defaults in the .perlcrc of the repository.',
);

has 'config_delete' => (
    is            => 'ro',
    isa           => 'Bool',
    default       => 0,
    traits        => [qw(Getopt Control)],
    cmd_flag      => 'config-delete',
    documentation => 'Delete the given options from the defaults in the .perlcrc of the repository.',
);

has 'config_list' => (
    is            => 'ro',
    isa           => 'Bool',
    default       => 0,
    traits        => [qw(Getopt Control)],
    cmd_flag      => 'config-list',
    documentation => 'List the defaults in the .perlcrc of the repository.',
);

has 'env_override_cmd' => (
    is            => 'ro',
    isa           => 'ArrayRef[Str]',
    default       => sub { [] },
    traits        => [qw(Getopt Plugin Savable)],
    plugin_module => 'MyCompileCheck::Plugin::EnvOverrideCmd',
    cmd_flag      => 'env-override-cmd',
    documentation => 'A command that prints a json hash of key/value pairs to set in %ENV.',
);

has 'env_override_json' => (
    is            => 'ro',
    isa           => 'ArrayRef[Str]',
    default       => sub { [] },
    traits        => [qw(Getopt Plugin Savable)],
    plugin_module => 'MyCompileCheck::Plugin::EnvOverrideJson',
    cmd_flag      => 'env-override-json',
    documentation => 'A json hash of key/value pairs to set in %ENV.',
);

has 'ignore' => (
    is            => 'ro',
    isa           => 'ArrayRef[Str]',
    default       => sub { [] },
    traits        => [qw(Getopt Savable)],
    documentation => 'Ignore the specified file, directory, package, or namespace.',
);

has 'name' => (
    is            => 'ro',
    isa           => 'Str',
    traits        => [qw(Getopt Savable)],
    documentation => 'Suffix for the generated script that is compile checked.',
);

has 'plugin' => (
    is            => 'ro',
    isa           => 'ArrayRef[Str]',
    default       => sub { [] },
    traits        => [qw(Getopt Savable)],
    documentation => 'Add a Plugin to the compile check script, as Module=Optional String Configuration.',
);

has 'repository' => (
    is            => 'ro',
    isa           => 'Str',
    traits        => [qw(Getopt Control)],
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

# The options that can be saved in the .perlcrc, sorted by name
sub savable_attributes {
    my $self = shift;

    return
        sort { $a->name cmp $b->name }
        grep { $_->does('MyCompileCheck::Meta::Attribute::Trait::Savable') }
        $self->meta->get_all_attributes;
}

# The command line option without the dashes, used in messages
sub option_name {
    my ( $self, $attr ) = @_;

    return $attr->can('has_cmd_flag') && $attr->has_cmd_flag ? $attr->cmd_flag : $attr->name;
}

# True if the option was given, rather than left as its default
sub is_specified {
    my ( $self, $attr ) = @_;

    return 0 if !$attr->has_value($self);

    my $value = $attr->get_value($self);

    return scalar @$value if ref $value eq 'ARRAY';

    return defined $value && ( !$attr->has_default || $value ne $attr->default($self) );
}

# The savable options that were given
sub specified_savable_attributes {
    my $self = shift;

    return grep { $self->is_specified($_) } $self->savable_attributes;
}

# Error if given options which cannot be saved, other than Control options when they are allowed
sub _validate_only_savable {
    my ( $self, %args ) = @_;

    my @unsavable
        = grep { !$_->does('MyCompileCheck::Meta::Attribute::Trait::Savable') }
        grep { !$args{allow_control} || !$_->does('MyCompileCheck::Meta::Attribute::Trait::Control') }
        grep { $_->does('MooseX::Getopt::Meta::Attribute::Trait') && $self->is_specified($_) }
        $self->meta->get_all_attributes;

    if (@unsavable) {
        pod2usage(
            -msg     => join( ', ', map { '--' . $self->option_name($_) } @unsavable ) . ' cannot be saved',
            -verbose => 0,
        );
    }

    return;
}

# The savable options given to the right operand of add_savable and
# subtract_savable.  When the result is savable, the right operand may not be
# given any other option, except for Control options which are skipped.
sub _savable_operand_attributes {
    my ( $self, $other ) = @_;

    $other->_validate_only_savable( allow_control => 1 ) if $self->is_savable;

    return $other->specified_savable_attributes;
}

# A new CLI object with the savable options of $other added, keeping whether
# $self is savable.  The command line takes precedence over the savable
# defaults, and otherwise $other does.  Arrays are merged, with the values
# taking precedence last and skipping values already given, and a scalar
# taking precedence replaces the other.
sub add_savable {
    my ( $self, $other ) = @_;

    my ( $under, $over ) = $other->is_savable && !$self->is_savable ? ( $other, $self ) : ( $self, $other );

    my %args;

    for my $attr ( $self->_savable_operand_attributes($other) ) {
        my $value;

        if ( ref $attr->get_value($other) eq 'ARRAY' ) {
            my @values     = @{ $attr->get_value($under) };
            my %is_present = map { $_ => 1 } @values;

            $value = [ @values, grep { !$is_present{$_}++ } @{ $attr->get_value($over) } ];
        } else {
            $value = $over->is_specified($attr) ? $attr->get_value($over) : $attr->get_value($under);
        }

        $args{ $attr->name } = $value;
    }

    return $self->meta->clone_object( $self, %args );
}

# A new CLI object with the savable options of $other removed.  Only the given
# values are removed, and each must already be given.
sub subtract_savable {
    my ( $self, $other ) = @_;

    my $clone = $self->meta->clone_object($self);

    for my $attr ( $self->_savable_operand_attributes($other) ) {
        my $value = $attr->get_value($other);

        for my $subtract ( ref $value eq 'ARRAY' ? @$value : $value ) {
            my $present = $attr->get_value($clone);
            my @values  = ref $present eq 'ARRAY' ? @$present : $clone->is_specified($attr) ? $present : ();

            if ( !grep { $_ eq $subtract } @values ) {
                pod2usage( -msg => "--@{[ $self->option_name($attr) ]} $subtract is not saved", -verbose => 0 );
            }

            if ( ref $present eq 'ARRAY' ) {
                $attr->set_value( $clone, [ grep { $_ ne $subtract } @values ] );
            } elsif ( $attr->has_default ) {
                $attr->set_value( $clone, $attr->default($clone) );
            } else {
                $attr->clear_value($clone);
            }
        }
    }

    return $clone;
}

# The savable options that were given as command line options, one per line
sub format_savable {
    my $self = shift;

    my $output = '';

    for my $attr ( $self->specified_savable_attributes ) {
        my $value = $attr->get_value($self);

        $output .= "--@{[ $self->option_name($attr) ]} @{[ shell_quote($_) ]}\n" for ref $value eq 'ARRAY' ? @$value : $value;
    }

    return $output;
}

# The savable options that were given, keyed by attribute name, for the .perlcrc
sub TO_HASH {
    my $self = shift;

    return { map { $_->name => $_->get_value($self) } $self->specified_savable_attributes };
}

# Show the calling script's full POD for --man, before any other option is acted on
sub BUILD {
    my $self = shift;

    pod2usage( -verbose => 2, -exitval => 0 ) if $self->man;

    $self->_validate_only_savable if $self->is_savable;
}

# Show the calling script's POD for --help, instead of the generated usage
sub print_usage_text {
    my $self = shift;

    pod2usage( -verbose => 1, -exitval => 0 );
}

1;

__END__
