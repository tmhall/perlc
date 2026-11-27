package App::perlc::CLI;

use strict;
use warnings;

use Carp qw(confess);
use Getopt::Long ();
use List::Util qw(any);
use Moose;
use Pod::Usage qw(pod2usage);
use Text::Wrap qw(wrap);

use App::perlc::Meta::Attribute::Trait::ConfigOnly;
use App::perlc::Meta::Attribute::Trait::Global;
use App::perlc::Meta::Attribute::Trait::ImplementedByPlugin;
use App::perlc::Meta::Attribute::Trait::Savable;
use App::perlc::Util qw(shell_quote);

# Unknown options pass through to extra_argv: may be custom options in the
# .perlcrc, read only once lib dir known.  App::perlc process_custom_argv validates.
with 'MooseX::Getopt::GLD' => { getopt_conf => ['pass_through'] };

use namespace::autoclean;

# True for .perlcrc defaults: only savable options; command line overrides them
has 'is_savable' => (
    is     => 'ro',
    isa    => 'Bool',
    traits => ['NoGetopt'],
);

# perlc config's action: add, delete or list, as given, validated by
# App::perlc::Perlcrc.  Undef when running the compile check
has 'config_action' => (
    is     => 'ro',
    isa    => 'Maybe[Str]',
    traits => ['NoGetopt'],
);

# Custom option perlc config acts on, the word after its action; undef for the
# lib dir's defaults
has 'custom_option' => (
    is     => 'ro',
    isa    => 'Maybe[Str]',
    traits => ['NoGetopt'],
);

has 'description' => (
    is            => 'ro',
    isa           => 'Str',
    traits        => [qw(Getopt ConfigOnly)],
    documentation => 'The description of the custom option, shown by perlc config list and --help.',
);

has 'env_override_json' => (
    is            => 'ro',
    isa           => 'ArrayRef[Str]',
    traits        => [qw(Getopt ImplementedByPlugin Savable)],
    plugin_module => 'App::perlc::Plugin::EnvOverrideJson',
    cmd_flag      => 'env-override-json',
    documentation => 'A json hash of key/value pairs to set in %ENV.',
);

has 'fake_missing_cpan' => (
    is            => 'ro',
    isa           => 'ArrayRef[Str]',
    traits        => [qw(Getopt ImplementedByPlugin Savable)],
    plugin_module => 'App::perlc::Plugin::FakeMissingCpan',
    cmd_flag      => 'fake-missing-cpan',
    documentation => 'Fake a missing CPAN package, warning whenever it is used.',
);

# Option with plugin_setting: named as option with same plugin_module, plus
# suffix for setting, so sorts beside it in --help and says what it configures.
# Only changes display, so not savable
has 'fake_missing_cpan_quiet' => (
    is             => 'ro',
    isa            => 'Bool',
    traits         => [qw(Getopt ImplementedByPlugin)],
    plugin_module  => 'App::perlc::Plugin::FakeMissingCpan',
    plugin_setting => 'quiet',
    cmd_flag       => 'fake-missing-cpan-quiet',
    documentation  => 'Silence the warnings when a faked CPAN package is used.',
);

has 'ignore' => (
    is            => 'ro',
    isa           => 'ArrayRef[Str]',
    traits        => [qw(Getopt ImplementedByPlugin Savable)],
    plugin_module => 'App::perlc::Plugin::Ignore',
    cmd_aliases   => [qw(i)],
    documentation => 'Ignore the specified file, directory, package, or namespace.',
);

has 'isolated_namespace' => (
    is            => 'ro',
    isa           => 'ArrayRef[Str]',
    traits        => [qw(Getopt ImplementedByPlugin Savable)],
    plugin_module => 'App::perlc::Plugin::IsolatedNamespace',
    cmd_flag      => 'isolated-namespace',
    documentation => 'Compile the specified namespace last, failing if it was already loaded.',
);

has 'isolated_namespace_require' => (
    is             => 'ro',
    isa            => 'Bool',
    traits         => [qw(Getopt ImplementedByPlugin Savable)],
    plugin_module  => 'App::perlc::Plugin::IsolatedNamespace',
    plugin_setting => 'require_override',
    cmd_flag       => 'isolated-namespace-require',
    documentation  => 'Also fail on each require of an isolated namespace by code outside it.',
);

has 'lib_dir' => (
    is            => 'ro',
    isa           => 'Str',
    traits        => [qw(Getopt Global)],
    cmd_flag      => 'lib',
    documentation => 'The lib directory to compile check.',
);

has 'plugin' => (
    is            => 'ro',
    isa           => 'ArrayRef[Str]',
    traits        => [qw(Getopt Savable)],
    documentation => 'Add a Plugin to the generated script, as Module=Optional String Configuration.',
);

has 'script_id' => (
    is            => 'ro',
    isa           => 'Str',
    traits        => [qw(Getopt Savable)],
    cmd_flag      => 'script-id',
    documentation => 'Name the generated script perlc_<id>.pl, to tell it apart from other runs.',
);

has 'script_only' => (
    is            => 'ro',
    isa           => 'Bool',
    traits        => ['Getopt'],
    cmd_flag      => 'script-only',
    documentation => 'Write the generated script and print its full path, without running the compile check.',
);

has 'setup_do' => (
    is            => 'ro',
    isa           => 'ArrayRef[Str]',
    traits        => [qw(Getopt ImplementedByPlugin Savable)],
    plugin_module => 'App::perlc::Plugin::SetupDo',
    cmd_flag      => 'setup-do',
    documentation => 'A Perl file to run with do as the generated script starts, before any package is used.',
);

has 'setup_eval_cmd' => (
    is            => 'ro',
    isa           => 'ArrayRef[Str]',
    traits        => [qw(Getopt ImplementedByPlugin Savable)],
    plugin_module => 'App::perlc::Plugin::SetupEval',
    cmd_flag      => 'setup-eval-cmd',
    documentation => 'A command that prints Perl code to eval as the generated script starts, before any package is used.',
);

has 'verbose' => (
    is            => 'ro',
    isa           => 'Bool',
    traits        => [qw(Getopt ImplementedByPlugin)],
    plugin_module => 'App::perlc::Plugin::Verbose',
    cmd_aliases   => [qw(v)],
    documentation => 'Print each package name as it is compile checked.',
);

has 'warn_with_stack_trace' => (
    is            => 'ro',
    isa           => 'Bool',
    traits        => [qw(Getopt ImplementedByPlugin)],
    plugin_module => 'App::perlc::Plugin::WarnWithStackTrace',
    cmd_flag      => 'warn-with-stack-trace',
    documentation => 'Trap perl warnings to add a stack trace to them.',
);

has 'man' => (
    is            => 'ro',
    isa           => 'Bool',
    traits        => ['Getopt'],
    documentation => 'Print the full documentation.',
);

# --help deferred until lib dir known, so its .perlcrc custom options list with the
# rest.  MooseX::Getopt prints usage and exits on parsing the help flag, so taken
# out of argv here, given to constructor, acted on by App::perlc process_configuration.
#
# Exact spellings only: an abbreviation such as --us could be another option's.
# A value spelled like the flag (--description --help) is taken as it, as this
# pass knows no other options; --description=--help is not.
#
# Then perlc config's words, before the options: action (list when none), then
# custom option name.  Taken as given; App::perlc::Perlcrc validates, after --help.
around new_with_options => sub {
    my ( $orig, $class, %params ) = @_;

    my $cli_field = $class->meta->find_attribute_by_name('help_flag');
    my $spec      = join '|', $cli_field->cmd_flag, @{ $cli_field->cmd_aliases };

    my @argv = @{ $params{argv} // \@ARGV };
    my $help;

    Getopt::Long::Parser->new( config => [qw(pass_through no_auto_abbrev)] )->getoptionsfromarray( \@argv, $spec => \$help );

    my %config_words;

    if ( @argv && $argv[0] eq 'config' ) {
        shift @argv;

        $config_words{config_action} = @argv && $argv[0] !~ /\A-/ ? shift @argv : 'list';

        if ( @argv && $argv[0] !~ /\A-/ ) {
            $config_words{custom_option} = shift @argv;
        }
    }

    return $class->$orig( %params, %config_words, argv => \@argv, ( $help ? ( help_flag => 1 ) : () ) );
};

# Calling script's full POD for --man, before acting on any other option
sub BUILD {
    my $self = shift;

    pod2usage( -verbose => 2, -exitval => 0 ) if $self->man;

    $self->_validate_only_savable if $self->is_savable;

    return;
}

# Fields of the options implemented by plugins, sorted by name
sub options_implemented_by_plugins {
    my $self = shift;

    my @options_implemented_by_plugins = sort { $a->name cmp $b->name }
        grep { $_->does('ImplementedByPlugin') } $self->meta->get_all_attributes;

    return @options_implemented_by_plugins;
}

# Fields of the options savable in .perlcrc, sorted by name
sub savable_options {
    my $self = shift;

    my @savable_options = sort { $a->name cmp $b->name }
        grep { $_->does('Savable') } $self->meta->get_all_attributes;

    return @savable_options;
}

# Command line option without dashes, for messages
sub option_name {
    my ( $self, $cli_field ) = @_;

    return $cli_field->can('has_cmd_flag') && $cli_field->has_cmd_flag ? $cli_field->cmd_flag : $cli_field->name;
}

# Every name Getopt::Long recognizes for the options, with aliases and Bool negations
sub getopt_names {
    my $class = shift;

    my @names;

    for my $cli_field ( grep { $_->does('Getopt') } $class->meta->get_all_attributes ) {
        my @flags = ( $class->option_name($cli_field), @{ $cli_field->cmd_aliases // [] } );

        push @names, @flags;

        if ( my $type = $cli_field->type_constraint ) {
            if ( $type->is_a_type_of('Bool') ) {
                push @names, map { ( "no$_", "no-$_" ) } @flags;
            }
        }
    }

    return @names;
}

# True if option given.  A field is set only when given; an empty list, as from
# a hand-edited ignore: [], is not given
sub is_specified {
    my ( $self, $cli_field ) = @_;

    return 0 if !$cli_field->has_value($self);

    my $value        = $cli_field->get_value($self);
    my $is_specified = ref $value eq 'ARRAY' ? scalar @$value : defined $value;

    return $is_specified;
}

# Fields of the savable options given
sub specified_savable_options {
    my $self = shift;

    return grep { $self->is_specified($_) } $self->savable_options;
}

# perlc config's actions
sub CONFIG_ACTIONS {
    return qw(add delete list);
}

# True for perlc config $action, which must be one of CONFIG_ACTIONS
sub is_config_action {
    my ( $self, $action ) = @_;

    if ( !any { $action eq $_ } CONFIG_ACTIONS() ) {
        confess "Unknown config action: $action";
    }

    return defined $self->config_action && $self->config_action eq $action;
}

# Error on given options that can't be saved.  With allow_global_and_config_only,
# also the Global and ConfigOnly ones, which perlc config takes but doesn't save
sub _validate_only_savable {
    my ( $self, %args ) = @_;

    my $allow_global_and_config_only = delete $args{allow_global_and_config_only};

    confess "Unrecognized parameters: @{[ keys %args ]}" if keys %args;

    my @allowed_traits = ( 'Savable', $allow_global_and_config_only ? qw(Global ConfigOnly) : () );

    my @unsavable = grep {
        my $cli_field = $_;
        !any { $cli_field->does($_) } @allowed_traits;
    } grep { $_->does('Getopt') && $self->is_specified($_) } $self->meta->get_all_attributes;

    if (@unsavable) {
        pod2usage(
            -msg     => join( ', ', map { '--' . $self->option_name($_) } @unsavable ) . ' cannot be saved',
            -verbose => 0,
        );
    }

    return;
}

# Fields of the options given to $other, for merge_cli and remove_cli to apply to $self.  $self
# savable: $other given only savable options, Global and ConfigOnly skipped,
# only savable applied.  Else every option given to $other applied.
sub _operand_options {
    my ( $self, $other ) = @_;

    if ( $self->is_savable ) {
        $other->_validate_only_savable( allow_global_and_config_only => 1 );

        return $other->specified_savable_options;
    }

    my @operand_options = sort { $a->name cmp $b->name }
        grep { $_->does('Getopt') && $other->is_specified($_) } $other->meta->get_all_attributes;

    return @operand_options;
}

# Merge options given to $other into $self, in place; returns $self.  Arrays:
# $other's values after $self's, skipping those present.  Scalars: $other's replaces.
sub merge_cli {
    my ( $self, $other ) = @_;

    for my $cli_field ( $self->_operand_options($other) ) {
        my $value = $cli_field->get_value($other);

        if ( ref $value eq 'ARRAY' ) {
            my @values     = $self->is_specified($cli_field) ? @{ $cli_field->get_value($self) } : ();
            my %is_present = map { $_ => 1 } @values;

            $value = [ @values, grep { !$is_present{$_}++ } @$value ];
        }

        $cli_field->set_value( $self, $value );
    }

    return $self;
}

# Remove options given to $other from $self, in place; returns $self.  Only the
# given values removed, each already given to $self.
sub remove_cli {
    my ( $self, $other ) = @_;

    for my $cli_field ( $self->_operand_options($other) ) {
        my $value = $cli_field->get_value($other);

        for my $remove ( ref $value eq 'ARRAY' ? @$value : $value ) {
            my $present = $cli_field->get_value($self);
            my @values
                = !$self->is_specified($cli_field) ? ()
                : ref $present eq 'ARRAY'          ? @$present
                :                                    $present;

            if ( !any { $_ eq $remove } @values ) {
                pod2usage( -msg => $self->_format_option( $cli_field, $remove ) . ' is not saved', -verbose => 0 );
            }

            # Only a list keeps values: a scalar's one value was removed
            if ( my @kept_values = grep { $_ ne $remove } @values ) {
                $cli_field->set_value( $self, \@kept_values );
            } else {
                $cli_field->clear_value($self);
            }
        }
    }

    return $self;
}

# Savable options given, as command line options, one per line
sub format_savable {
    my $self = shift;

    my $output = '';

    for my $cli_field ( $self->specified_savable_options ) {
        my $value = $cli_field->get_value($self);

        for my $one_value ( ref $value eq 'ARRAY' ? @$value : $value ) {
            $output .= $self->_format_option( $cli_field, $one_value ) . "\n";
        }
    }

    return $output;
}

# Option $cli_field given $value, as on the command line: a Bool is a flag, --no-
# when false; else the flag, then the value shell quoted
sub _format_option {
    my ( $self, $cli_field, $value ) = @_;

    my $flag = $self->option_name($cli_field);

    if ( $cli_field->type_constraint->is_a_type_of('Bool') ) {
        my $formatted_bool = $value ? "--$flag" : "--no-$flag";
        return $formatted_bool;
    }

    my $formatted_option = "--$flag @{[ shell_quote($value) ]}";

    return $formatted_option;
}

# Savable options given, by attribute name, for .perlcrc
sub TO_HASH {
    my $self = shift;

    return { map { $_->name => $_->get_value($self) } $self->specified_savable_options };
}

# Savable CLI object of defaults TO_HASH saved as $hash: only savable options,
# valid values.  Errors name $field of .perlcrc at $path
sub FROM_HASH {
    my ( $class, $hash, $path, $field ) = @_;

    if ( ref $hash ne 'HASH' ) {
        die "$path must have $field as a yaml hash\n";
    }

    my %cli_field_for_name = map { $_->name => $_ } $class->savable_options;

    for my $name ( sort keys %$hash ) {
        my $cli_field = $cli_field_for_name{$name}
            or die "$path has $field $name, which cannot be saved\n";

        if ( !$cli_field->type_constraint->check( $hash->{$name} ) ) {
            die "$path has an invalid value for $field $name\n";
        }
    }

    return $class->new( %$hash, is_savable => 1 );
}

# Short summary for --help, from the options' docs; full descriptions left to
# --man.  perlc config gets its own.  .perlcrc custom options follow when its
# App::perlc::Perlcrc is given (lib dir known).
sub print_help {
    my ( $self, $perlcrc ) = @_;

    my @documented_options = sort { $a->insertion_order <=> $b->insertion_order }
        grep { $_->name ne 'help_flag' }
        grep { $_->does('Getopt') && $_->has_documentation } $self->meta->get_all_attributes;

    # Each option's flags, with any value it takes, and its doc
    my %row_for;

    for my $cli_field (@documented_options) {
        my $flags = do {
            my @flags = (    #
                $self->option_name($cli_field),
                @{ $cli_field->cmd_aliases // [] }
            );

            join ' ', map { length > 1 ? "--$_" : "-$_" } @flags;
        };

        if ( my $type = $cli_field->type_constraint ) {
            if ( !$type->is_a_type_of('Bool') ) {
                $flags .= $type->is_a_type_of('ArrayRef') ? ' <value>...' : ' <value>';
            }
        }

        $row_for{ $cli_field->name } = [ $flags, $cli_field->documentation ];
    }

    my $help_row = [ '--help -?', 'Print this summary of the options.' ];

    ( my $script = $0 ) =~ s{.*/}{};

    my ( $usage, @sections, $footer );

    if ( defined $self->config_action ) {
        my @global_and_config_only_options = grep { $_->does('Global') || $_->does('ConfigOnly') } @documented_options;
        my @savable_options                = grep { $_->does('Savable') } @documented_options;

        $usage
            = "Usage: $script config add [<name>[=<TOKEN>]] [--description <text>] [options to save]\n"
            . "       $script config delete [<name>] [options to delete]\n"
            . "       $script config list [<name>]\n\n"
            . "Saves options in the lib directory's .perlcrc: as its defaults, or given\n"
            . "a <name>, behind the custom option $script --<name>.  A new <name> needs a\n"
            . "--description.  Given =<TOKEN>, an all-caps word, --<name> takes a value,\n"
            . "filled in wherever the options saved behind it hold <TOKEN>.  Deleting a\n"
            . "<name> without options deletes all of it, and $script config alone lists\n"
            . "everything saved.\n";

        @sections = (
            {   heading => 'Options:',
                rows    => [ ( map { $row_for{ $_->name } } @global_and_config_only_options ), $help_row ],
            },
            {   heading => 'Options that can be saved:',
                rows    => [ map { $row_for{ $_->name } } @savable_options ],
            },
        );

        $footer = "Run with --man for the full documentation.\n";

    } else {
        my @run_options = grep { !$_->does('ConfigOnly') } @documented_options;

        $usage = "Usage: $script [options]\n" . "       $script config add|delete|list [<name>] [options]\n";

        @sections = (
            {   heading => 'Options:',
                rows    => [ ( map { $row_for{ $_->name } } @run_options ), $help_row ],
            },
        );

        $footer = "Run $script config --help for saving options in the .perlcrc,\n" . "or --man for the full documentation.\n";
    }

    if ( $perlcrc && ( my @custom_options = $perlcrc->custom_options->all ) ) {
        push @sections, {    #
            heading => "Custom options saved in @{[ $perlcrc->path ]}:",
            rows    => [ map { [ '--' . $_->flag, $_->description ] } @custom_options ],
        };
    }

    my ($flags_width) = sort { $b <=> $a } map { length $_->[0] } map { @{ $_->{rows} } } @sections;

    # Descriptions wrapped to an 80-column terminal, under one shared column
    local $Text::Wrap::columns  = 80;
    local $Text::Wrap::huge     = 'overflow';
    local $Text::Wrap::unexpand = 0;
    my $description_indent = ' ' x ( 4 + $flags_width + 2 );

    print $usage;

    for my $section (@sections) {
        print "\n$section->{heading}\n\n";

        for my $row ( @{ $section->{rows} } ) {
            my ( $flags, $description ) = @$row;
            print wrap( sprintf( '    %-*s  ', $flags_width, $flags ), $description_indent, $description ), "\n";
        }
    }

    print "\n$footer";

    exit 0;
}

1;

__END__
