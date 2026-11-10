package App::perlc::CLI;

use strict;
use warnings;

use Getopt::Long ();
use List::Util qw(any);
use Pod::Usage qw(pod2usage);
use Moose;

# Unknown options are passed through to extra_argv, as they may be config
# options saved in the .perlcrc, which is only read once the repository is
# known.  They are validated by App::perlc process_custom_argv.
with 'MooseX::Getopt::GLD' => { getopt_conf => ['pass_through'] };

use App::perlc::Meta::Attribute::Trait::Control;
use App::perlc::Meta::Attribute::Trait::Plugin;
use App::perlc::Meta::Attribute::Trait::Savable;
use App::perlc::Meta::Attribute::Trait::Synonym;
use App::perlc::Util qw(shell_quote);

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
    traits        => [qw(Getopt Synonym Control)],
    cmd_flag      => 'config-add',
    cmd_synonyms  => [qw(config-save)],
    documentation => 'Save the given options as defaults in the .perlcrc of the repository.',
);

has 'config_delete' => (
    is            => 'ro',
    isa           => 'Bool',
    default       => 0,
    traits        => [qw(Getopt Synonym Control)],
    cmd_flag      => 'config-delete',
    cmd_synonyms  => [qw(config-remove config-subtract)],
    documentation => 'Delete the given options from the defaults in the .perlcrc of the repository.',
);

has 'config_description' => (
    is            => 'ro',
    isa           => 'Str',
    traits        => [qw(Getopt Control)],
    cmd_flag      => 'config-description',
    documentation => 'The description of the --config-option, for --config-list.',
);

has 'config_list' => (
    is            => 'ro',
    isa           => 'Bool',
    default       => 0,
    traits        => [qw(Getopt Control)],
    cmd_flag      => 'config-list',
    documentation => 'List the defaults in the .perlcrc of the repository.',
);

has 'config_option' => (
    is            => 'ro',
    isa           => 'Str',
    traits        => [qw(Getopt Control)],
    cmd_flag      => 'config-option',
    documentation => 'Act on the config saved for this custom option, which applies it when given.',
);

has 'env_override_cmd' => (
    is            => 'ro',
    isa           => 'ArrayRef[Str]',
    default       => sub { [] },
    traits        => [qw(Getopt Plugin Savable)],
    plugin_module => 'App::perlc::Plugin::EnvOverrideCmd',
    cmd_flag      => 'env-override-cmd',
    documentation => 'A command that prints a json hash of key/value pairs to set in %ENV.',
);

has 'env_override_json' => (
    is            => 'ro',
    isa           => 'ArrayRef[Str]',
    default       => sub { [] },
    traits        => [qw(Getopt Plugin Savable)],
    plugin_module => 'App::perlc::Plugin::EnvOverrideJson',
    cmd_flag      => 'env-override-json',
    documentation => 'A json hash of key/value pairs to set in %ENV.',
);

has 'fake_missing_cpan' => (
    is            => 'ro',
    isa           => 'ArrayRef[Str]',
    default       => sub { [] },
    traits        => [qw(Getopt Plugin Savable)],
    plugin_module => 'App::perlc::Plugin::FakeMissingCpan',
    cmd_flag      => 'fake-missing-cpan',
    documentation => 'Fake a missing CPAN package, warning whenever it is used.',
);

has 'ignore' => (
    is            => 'ro',
    isa           => 'ArrayRef[Str]',
    default       => sub { [] },
    traits        => [qw(Getopt Plugin Savable)],
    plugin_module => 'App::perlc::Plugin::Ignore',
    cmd_aliases   => [qw(i)],
    documentation => 'Ignore the specified file, directory, package, or namespace.',
);

has 'isolated_namespace' => (
    is            => 'ro',
    isa           => 'ArrayRef[Str]',
    default       => sub { [] },
    traits        => [qw(Getopt Plugin Savable)],
    plugin_module => 'App::perlc::Plugin::IsolatedNamespace',
    cmd_flag      => 'isolated-namespace',
    cmd_aliases   => [qw(defer)],
    documentation => 'Compile the specified namespace last, failing if it was already loaded.',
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

# Only changes the display, so it is not savable
has 'quiet_fake_missing_cpan' => (
    is               => 'ro',
    isa              => 'Bool',
    default          => 0,
    traits           => [qw(Getopt Plugin)],
    plugin_module    => 'App::perlc::Plugin::FakeMissingCpan',
    plugin_attribute => 'quiet',
    cmd_flag         => 'quiet-fake-missing-cpan',
    documentation    => 'Silence the warnings when a faked CPAN package is used.',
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
    plugin_module => 'App::perlc::Plugin::Verbose',
    cmd_aliases   => [qw(v)],
    documentation => 'Print each package name as it is compile checked.',
);

has 'warn_with_stack_trace' => (
    is            => 'ro',
    isa           => 'Bool',
    default       => 0,
    traits        => [qw(Getopt Plugin)],
    plugin_module => 'App::perlc::Plugin::WarnWithStackTrace',
    cmd_flag      => 'warn-with-stack-trace',
    cmd_aliases   => [qw(w)],
    documentation => 'Trap perl warnings to add a stack trace to them.',
);

has 'man' => (
    is            => 'ro',
    isa           => 'Bool',
    default       => 0,
    traits        => ['Getopt'],
    documentation => 'Print the full documentation.',
);

# --help is deferred until the repository is known, so that the config options
# saved in its .perlcrc can be listed with the others.  MooseX::Getopt prints
# its own usage and exits when it parses the help flag from the command line,
# so the flag is taken out of argv here first, and given to the constructor
# instead, to be acted on by App::perlc process_configuration.
#
# Only the exact spellings are recognised, as an abbreviation such as --us
# could also be one of another option.  A value that is spelled like the help
# flag, as in --config-description --help, is taken as the flag, as this pass
# knows nothing of the other options; --config-description=--help is not.
around new_with_options => sub {
    my ( $orig, $class, %params ) = @_;

    my $attr = $class->meta->find_attribute_by_name('help_flag');
    my $spec = join '|', $attr->cmd_flag, @{ $attr->cmd_aliases };

    my @argv = @{ $params{argv} // \@ARGV };
    my $help;

    Getopt::Long::Parser->new( config => [qw(pass_through no_auto_abbrev)] )->getoptionsfromarray( \@argv, $spec => \$help );

    return $class->$orig( %params, argv => \@argv, ( $help ? ( help_flag => 1 ) : () ) );
};

# Show the calling script's full POD for --man, before any other option is acted on
sub BUILD {
    my $self = shift;

    pod2usage( -verbose => 2, -exitval => 0 ) if $self->man;

    $self->_validate_only_savable if $self->is_savable;

    return;
}

# The options that are implemented as plugins, sorted by name
sub plugin_attributes {
    my $self = shift;

    my @attributes = sort { $a->name cmp $b->name }
        grep { $_->does('App::perlc::Meta::Attribute::Trait::Plugin') } $self->meta->get_all_attributes;

    return @attributes;
}

# The options that can be saved in the .perlcrc, sorted by name
sub savable_attributes {
    my $self = shift;

    my @attributes = sort { $a->name cmp $b->name }
        grep { $_->does('App::perlc::Meta::Attribute::Trait::Savable') } $self->meta->get_all_attributes;

    return @attributes;
}

# The command line option without the dashes, used in messages
sub option_name {
    my ( $self, $attr ) = @_;

    return $attr->can('has_cmd_flag') && $attr->has_cmd_flag ? $attr->cmd_flag : $attr->name;
}

# Every name that Getopt::Long recognizes for the options, including the
# aliases and the negations of the Bool options
sub getopt_names {
    my $class = shift;

    my @names;

    for my $attr ( grep { $_->does('MooseX::Getopt::Meta::Attribute::Trait') } $class->meta->get_all_attributes ) {
        my @flags = ( $class->option_name($attr), @{ $attr->can('cmd_aliases') && $attr->cmd_aliases || [] } );

        push @names, @flags;

        my $type = $attr->type_constraint;
        if ( $type && $type->is_a_type_of('Bool') ) {
            push @names, map { ( "no$_", "no-$_" ) } @flags;
        }
    }

    return @names;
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

    my @unsavable = grep { !$_->does('App::perlc::Meta::Attribute::Trait::Savable') }
        grep { !$args{allow_control} || !$_->does('App::perlc::Meta::Attribute::Trait::Control') }
        grep { $_->does('MooseX::Getopt::Meta::Attribute::Trait') && $self->is_specified($_) } $self->meta->get_all_attributes;

    if (@unsavable) {
        pod2usage(
            -msg     => join( ', ', map { '--' . $self->option_name($_) } @unsavable ) . ' cannot be saved',
            -verbose => 0,
        );
    }

    return;
}

# The command line options given to $other, which merge_cli and remove_cli
# apply to $self.  When $self is savable, $other may only be given savable
# options, except for Control options which are skipped, and only the savable
# options are applied.  Otherwise every option given to $other is applied.
sub _operand_attributes {
    my ( $self, $other ) = @_;

    if ( $self->is_savable ) {
        $other->_validate_only_savable( allow_control => 1 );

        return $other->specified_savable_attributes;
    }

    my @attributes = sort { $a->name cmp $b->name }
        grep { $_->does('MooseX::Getopt::Meta::Attribute::Trait') && $other->is_specified($_) } $other->meta->get_all_attributes;

    return @attributes;
}

# Merge the options given to $other into $self, in place, and return $self.
# Arrays are merged, with the values of $other after those of $self, skipping
# values already present, and a scalar given to $other replaces that of $self.
sub merge_cli {
    my ( $self, $other ) = @_;

    for my $attr ( $self->_operand_attributes($other) ) {
        my $value = $attr->get_value($other);

        if ( ref $value eq 'ARRAY' ) {
            my @values     = @{ $attr->get_value($self) };
            my %is_present = map { $_ => 1 } @values;

            $value = [ @values, grep { !$is_present{$_}++ } @$value ];
        }

        $attr->set_value( $self, $value );
    }

    return $self;
}

# Remove the options given to $other from $self, in place, and return $self.
# Only the given values are removed, and each must already be given to $self.
sub remove_cli {
    my ( $self, $other ) = @_;

    for my $attr ( $self->_operand_attributes($other) ) {
        my $value = $attr->get_value($other);

        for my $remove ( ref $value eq 'ARRAY' ? @$value : $value ) {
            my $present = $attr->get_value($self);
            my @values  = ref $present eq 'ARRAY' ? @$present : $self->is_specified($attr) ? $present : ();

            if ( !any { $_ eq $remove } @values ) {
                pod2usage( -msg => "--@{[ $self->option_name($attr) ]} $remove is not saved", -verbose => 0 );
            }

            if ( ref $present eq 'ARRAY' ) {
                $attr->set_value( $self, [ grep { $_ ne $remove } @values ] );
            } elsif ( $attr->has_default ) {
                $attr->set_value( $self, $attr->default($self) );
            } else {
                $attr->clear_value($self);
            }
        }
    }

    return $self;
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

# The savable CLI object of the defaults saved as $hash by TO_HASH, which must
# only have savable options with valid values.  Errors name the $field of the
# .perlcrc at $path.
sub FROM_HASH {
    my ( $class, $hash, $path, $field ) = @_;

    if ( ref $hash ne 'HASH' ) {
        pod2usage( -msg => "$path must have $field as a yaml hash", -verbose => 0 );
    }

    my %attr_for_name = map { $_->name => $_ } $class->savable_attributes;

    for my $name ( sort keys %$hash ) {
        my $attr = $attr_for_name{$name}
            or pod2usage( -msg => "$path has $field $name, which cannot be saved", -verbose => 0 );

        if ( !$attr->type_constraint->check( $hash->{$name} ) ) {
            pod2usage( -msg => "$path has an invalid value for $field $name", -verbose => 0 );
        }
    }

    return $class->new( %$hash, is_savable => 1 );
}

# Show a short summary of the options for --help, from their documentation,
# leaving the full descriptions to --man.  The config options saved in the
# .perlcrc follow when its App::perlc::Perlcrc is given, which requires
# the repository to be known.
sub print_help {
    my ( $class, $perlcrc ) = @_;

    my @rows;

    for my $attr (
        sort { $a->insertion_order <=> $b->insertion_order }
        grep { $_->name ne 'help_flag' }
        grep { $_->does('MooseX::Getopt::Meta::Attribute::Trait') && $_->has_documentation } $class->meta->get_all_attributes
        )
    {
        my %synonym = map { $_ => 1 } @{ $attr->can('cmd_synonyms') && $attr->cmd_synonyms || [] };

        my @flags
            = ( $class->option_name($attr), grep { !$synonym{$_} } @{ $attr->can('cmd_aliases') && $attr->cmd_aliases || [] } );
        my $flags = join ' ', map { length > 1 ? "--$_" : "-$_" } @flags;

        my $type = $attr->type_constraint;
        if ( $type && !$type->is_a_type_of('Bool') ) {
            $flags .= $type->is_a_type_of('ArrayRef') ? ' <value>...' : ' <value>';
        }

        push @rows, [ $flags, $attr->documentation ];
    }

    push @rows, [ '--help -?', 'Print this summary of the options.' ];

    my @option_rows = $perlcrc ? map { [ "--$_", $perlcrc->config_option_description($_) ] } $perlcrc->config_options : ();

    my ($width) = sort { $b <=> $a } map { length $_->[0] } @rows, @option_rows;

    ( my $script = $0 ) =~ s{.*/}{};

    print "Usage: $script [options]\n\n";
    printf "    %-*s  %s\n", $width, @$_ for @rows;

    if (@option_rows) {
        print "\nConfig options saved in @{[ $perlcrc->path ]}:\n\n";
        printf "    %-*s  %s\n", $width, @$_ for @option_rows;
    }

    print "\nRun with --man for the full documentation.\n";

    exit 0;
}

1;

__END__
