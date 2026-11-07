package MyCompileCheck::Perlcrc;

use strict;
use warnings;

use Carp qw(confess);
use CPAN::Meta::YAML ();
use MooseX::Singleton;
use Pod::Usage qw(pod2usage);

# Circular, as MyCompileCheck also uses this package, but only needed at runtime
use MyCompileCheck ();
use MyCompileCheck::CLI;

use namespace::autoclean;

# The .perlcrc in the repository directory, which both marks the directory as
# a repository and holds the defaults saved with --config-add.  The defaults
# are held as a CLI object with only the Savable options given, and the file
# is this object serialized as yaml, which puts each array element on its
# own line so that the git history of a .perlcrc shows when each was added.
#
# The config options saved with --config-add --config-option are held the
# same way, each with its description, and are only merged when their custom
# option is given on the command line:
#
#     option:
#       no-soap:
#         description: Skip the slow Soap modules
#         default:
#           ignore:
#             - Soap::
#
# Every field is loaded together when the instance is built, and saved
# together.  A change to the defaults is applied to the default CLI object in
# place with merge_cli or remove_cli, which validates the command line against
# it, as the default is savable, and then saved.

my $BASENAME = '.perlcrc';

has 'path' => (
    is       => 'ro',
    isa      => 'Path::Tiny',
    required => 1,
);

# Set when the .perlcrc is loaded, along with every other saved field
has 'default' => (
    is       => 'ro',
    isa      => 'MyCompileCheck::CLI',
    required => 1,
);

# The config options, keyed by the name of their custom command line option,
# each a hash of its description and its savable CLI object of defaults
has '_option' => (
    is       => 'ro',
    init_arg => 'option',
    isa      => 'HashRef[HashRef]',
    default  => sub { {} },
);

# The names of the config options, sorted
sub config_options {
    my $self = shift;

    return sort keys %{ $self->_option };
}

# The description of the config option $name
sub config_option_description {
    my ( $self, $name ) = @_;

    return $self->_config_option($name)->{description};
}

# The savable CLI object of the defaults of the config option $name
sub config_option_cli {
    my ( $self, $name ) = @_;

    return $self->_config_option($name)->{default};
}

# The config option $name, which must be saved
sub _config_option {
    my ( $self, $name ) = @_;

    return $self->_option->{$name} // confess("No config option $name is saved");
}

# Every field is loaded from the .perlcrc of the repository when the instance
# is built, with any given arguments taking precedence.  This is done here
# rather than in BUILD, which MooseX::Singleton does not call once immutable.
around BUILDARGS => sub {
    my ( $orig, $class, @args ) = @_;

    my $args = $class->$orig(@args);

    my $path = $args->{path} // do {
        my $repository_path = MyCompileCheck->instance->repository_path
            or confess('MyCompileCheck must determine the repository_path before the .perlcrc is loaded');

        $repository_path->child($BASENAME);
    };

    return { %{ $class->_load($path) }, %$args, path => $path };
};

# True if the directory is a repository
sub is_in_dir {
    my ( $class, $dir ) = @_;

    return $dir->child($BASENAME)->exists;
}

# Every field saved in the .perlcrc at $path, keyed by its name.  An empty
# .perlcrc has nothing saved.
sub _load {
    my ( $class, $path ) = @_;

    my $fields = $class->_read_fields($path);

    return {
        default => $class->_load_default( $path, 'default', $fields->{default} // {} ),
        option  => $class->_load_option( $path, $fields->{option} // {} ),
    };
}

# The saved config options, a yaml hash of each name to its description and defaults
sub _load_option {
    my ( $class, $path, $saved ) = @_;

    if ( ref $saved ne 'HASH' ) {
        pod2usage( -msg => "$path must have option as a yaml hash", -verbose => 0 );
    }

    my %option;

    for my $name ( sort keys %$saved ) {
        my $config = $saved->{$name};

        if ( my $error = $class->option_name_error($name) ) {
            pod2usage( -msg => "$path has option $name, which $error", -verbose => 0 );
        }

        if ( ref $config ne 'HASH' ) {
            pod2usage( -msg => "$path must have option $name as a yaml hash", -verbose => 0 );
        }

        if ( my @unknown = grep { $_ ne 'description' && $_ ne 'default' } sort keys %$config ) {
            pod2usage( -msg => "$path has option $name with unknown fields: @unknown", -verbose => 0 );
        }

        my $description = $config->{description};

        if ( !defined $description || ref \$description ne 'SCALAR' ) {
            pod2usage( -msg => "$path must have option $name description as a string", -verbose => 0 );
        }

        $option{$name} = {
            description => $description,
            default     => $class->_load_default( $path, "option $name default", $config->{default} // {} ),
        };
    }

    return \%option;
}

# Why $name cannot be used as a custom command line option, if it cannot.  It
# must not be any option that Getopt::Long already recognizes, including as an
# abbreviation, as those are parsed before the custom options.
sub option_name_error {
    my ( $class, $name ) = @_;

    if ( $name !~ /\A[a-zA-Z0-9][\w-]*\z/ ) {
        return 'may only contain letters, numbers, underscores, and dashes, and must not start with a dash or underscore';
    }

    if ( my ($builtin) = grep { 0 == index lc $_, lc $name } MyCompileCheck::CLI->getopt_names ) {
        return "conflicts with the existing --$builtin";
    }

    return;
}

# The .perlcrc parsed as a yaml hash of the saved fields
sub _read_fields {
    my ( $class, $path ) = @_;

    my $content = $path->slurp_utf8;

    # Empty file
    if ( $content =~ /\A\s*\z/ ) {
        return {};
    }

    my $documents = eval { CPAN::Meta::YAML->read_string($content) };

    if ( !$documents ) {
        ( my $error = $@ ) =~ s/ at \S+ line \d+\.?\n?\z//;
        pod2usage( -msg => "$path is not valid yaml: $error", -verbose => 0 );
    }

    my $fields = $documents->[0];

    if ( @$documents > 1 || ref $fields ne 'HASH' ) {
        pod2usage( -msg => "$path must be a yaml hash", -verbose => 0 );
    }

    return $fields;
}

# The saved defaults, a yaml hash of savable options, as a savable CLI object
sub _load_default {
    my ( $class, $path, $field, $saved ) = @_;

    if ( ref $saved ne 'HASH' ) {
        pod2usage( -msg => "$path must have $field as a yaml hash", -verbose => 0 );
    }

    my %attr_for_name = map { $_->name => $_ } MyCompileCheck::CLI->savable_attributes;

    for my $name ( sort keys %$saved ) {
        my $attr = $attr_for_name{$name}
            or pod2usage( -msg => "$path has $field $name, which cannot be saved", -verbose => 0 );

        if ( !$attr->type_constraint->check( $saved->{$name} ) ) {
            pod2usage( -msg => "$path has an invalid value for $field $name", -verbose => 0 );
        }
    }

    return MyCompileCheck::CLI->new( %$saved, is_savable => 1 );
}

# The command line, which the config options act on
sub cli_initial {
    return MyCompileCheck->instance->cli_initial;
}

# The name of the --config-option given on the command line, without any
# leading dashes, or undef
sub option_name {
    my $self = shift;

    my $name = $self->cli_initial->config_option;

    return if !defined $name;

    $name =~ s/\A--?//;

    return $name;
}

# The defaults acted on by the config options, which are those of the
# --config-option if given, and otherwise the repository wide defaults.
sub target_default {
    my $self = shift;

    my $name = $self->option_name;

    return defined $name ? $self->config_option_cli($name) : $self->default;
}

# The listing of the saved config, as command line options.  The repository
# wide defaults come first, followed by each config option as its custom
# option and description, with its own defaults indented beneath it.
sub format_config {
    my $self = shift;

    my @sections = ( $self->default->format_savable );

    for my $name ( $self->config_options ) {
        push @sections, $self->format_option($name);
    }

    return join "\n", grep { length } @sections;
}

# The listing of the config option $name
sub format_option {
    my ( $self, $name ) = @_;

    my $output = sprintf "--%s  # %s\n", $name, $self->config_option_description($name);
    $output .= $self->config_option_cli($name)->format_savable =~ s/^/    /mgr;

    return $output;
}

# The listing printed after a config action, of only what it acted on
sub format_target {
    my $self = shift;

    my $name = $self->option_name;

    return defined $name ? $self->format_option($name) : $self->default->format_savable;
}

# The --config-option and --config-description only modify a config action
sub validate_config_options {
    my $self = shift;

    my $cli = $self->cli_initial;

    if ( 1 < grep { $cli->$_ } qw(config_add config_delete config_list) ) {
        pod2usage( -msg => 'Only one of --config-add, --config-delete, and --config-list may be given.', -verbose => 0 );
    }

    my $name = $self->option_name;

    if ( defined $name && !grep { $cli->$_ } qw(config_add config_delete config_list) ) {
        pod2usage(
            -msg     => '--config-option requires one of --config-add, --config-delete, or --config-list.',
            -verbose => 0,
        );
    }

    if ( defined $cli->config_description && ( !defined $name || !$cli->config_add ) ) {
        pod2usage( -msg => '--config-description requires --config-add and --config-option.', -verbose => 0 );
    }

    return if !defined $name || $self->_option->{$name};

    if ( !$cli->config_add ) {
        pod2usage( -msg => "--config-option $name is not saved", -verbose => 0 );
    }

    if ( my $error = $self->option_name_error($name) ) {
        pod2usage( -msg => "--config-option $name $error", -verbose => 0 );
    }

    if ( !defined $cli->config_description ) {
        pod2usage( -msg => "--config-option $name is new, so requires a --config-description", -verbose => 0 );
    }

    return;
}

# These act on the .perlcrc alone, so they come before anything saved in it is
# validated, as a saved --ignore that no longer exists must still be deletable.
sub process_config_list_and_delete {
    my $self = shift;

    my $cli = $self->cli_initial;

    $self->validate_config_options;

    if ( $cli->config_list ) {
        print defined $self->option_name ? $self->format_option( $self->option_name ) : $self->format_config;
        exit 0;
    }

    if ( $cli->config_delete ) {
        my $name = $self->option_name;

        # Only the config option itself is given, so the whole of it is deleted
        if ( defined $name && !$cli->specified_savable_attributes ) {
            delete $self->_option->{$name};
            $self->save;
            print $self->format_config;
            exit 0;
        }

        $self->validate_savable_options('--config-delete');
        $self->target_default->remove_cli($cli);
        $self->save;
        print $self->format_target;
        exit 0;
    }

    return;
}

# The config $option must be given at least one savable option
sub validate_savable_options {
    my ( $self, $option ) = @_;

    my $cli = $self->cli_initial;

    if ( !$cli->specified_savable_attributes ) {
        pod2usage(
            -msg => "$option requires at least one of: "
                . join( ', ', map { '--' . $cli->option_name($_) } $cli->savable_attributes ),
            -verbose => 0,
        );
    }

    return;
}

# For --config-add, which comes after the options are validated by processing
# the ignores and plugins, so that nothing invalid is saved
sub process_config_add {
    my $self = shift;

    my $cli = $self->cli_initial;

    return if !$cli->config_add;

    my $name = $self->option_name;

    # Only changing the description of a config option
    if ( !defined $cli->config_description || $cli->specified_savable_attributes ) {
        $self->validate_savable_options('--config-add');
    }

    if ( defined $name ) {
        $self->_option->{$name} ||= { default => MyCompileCheck::CLI->new( is_savable => 1 ) };
        $self->_option->{$name}{description} = $cli->config_description if defined $cli->config_description;
    }

    $self->target_default->merge_cli($cli);
    $self->save;
    print $self->format_target;
    exit 0;
}

# The path is where this is saved, so it is not part of it
sub TO_HASH {
    my $self = shift;

    my %hash = ( default => $self->default->TO_HASH );

    if ( %{ $self->_option } ) {
        $hash{option} = {
            map {
                $_ => {
                    description => $self->config_option_description($_),
                    default     => $self->config_option_cli($_)->TO_HASH,
                }
            } $self->config_options
        };
    }

    return \%hash;
}

# Write every field to the .perlcrc
sub save {
    my $self = shift;

    $self->path->spew_utf8( CPAN::Meta::YAML->new( $self->TO_HASH )->write_string );

    return;
}

__PACKAGE__->meta->make_immutable;

1;

__END__
