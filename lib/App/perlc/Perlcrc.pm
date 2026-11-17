package App::perlc::Perlcrc;

use strict;
use warnings;

use CPAN::Meta::YAML ();
use List::Util qw(any);
use Moose;
use Pod::Usage qw(pod2usage);

# Circular, as App::perlc also uses this package, but only needed at runtime
use App::perlc ();
use App::perlc::CLI;
use App::perlc::Perlcrc::ConfigOption;
use App::perlc::Perlcrc::CustomOptions;
use App::perlc::Util qw(namespaces_in_lib_dir);

use namespace::autoclean;

# The .perlcrc in the repository directory, which both marks the directory as
# a repository and holds the defaults saved with --config-add.  The defaults
# are held as a CLI object with only the Savable options given, and the file
# is this object serialized as yaml, which puts each array element on its
# own line so that the git history of a .perlcrc shows when each was added.
#
# The .perlcrc also saves the namespaces of its lib dir, as
# namespaces_in_lib_dir works them out, such as App::perlc rather than App.
# --config-add saves them; they are not edited by hand.  When they differ
# from those observed now, the .perlcrc is out of date, or in the wrong dir:
#
#     namespaces:
#       - App::perlc
#
# The config options saved with --config-add --config-option are held as a
# App::perlc::Perlcrc::CustomOptions, each a ConfigOption with its
# description and its own savable CLI object, and are only merged when their
# custom option is given on the command line:
#
#     custom_options:
#       no-soap:
#         description: Skip the slow Soap modules
#         default_cli:
#           ignore:
#             - Soap::
#
# Each class serializes its own fields, with TO_HASH to save them and
# FROM_HASH to load and validate them, so the file holds only plain yaml
# hashes, arrays, and strings, not the internals of the objects.  Every field
# is loaded together by load, and saved together.  A
# change to the defaults is applied to the default CLI object in place with
# merge_cli or remove_cli, which validates the command line against it, as
# the default is savable, and then saved.

my $BASENAME = '.perlcrc';

# Written at the top of every .perlcrc for anyone who comes across it.  The
# whole file is rewritten by each save, so this is the only comment kept.
sub HEADER {
    return <<'END';
# The perlc configuration for this repository, which also marks this
# directory as a repository for perlc to find.  Comments added here are
# not kept.  See perldoc perlc.
END
}

# The dir holding the .perlcrc.  Not a saved field.
has 'dir' => (
    is       => 'ro',
    isa      => 'Path::Tiny',
    required => 1,
);

# Set when the .perlcrc is loaded, along with every other saved field
has 'default_cli' => (
    is       => 'ro',
    isa      => 'App::perlc::CLI',
    required => 1,
);

# The config options, keyed by the name of their custom command line option
has 'custom_options' => (
    is      => 'ro',
    isa     => 'App::perlc::Perlcrc::CustomOptions',
    default => sub { App::perlc::Perlcrc::CustomOptions->new },
);

# Namespaces of the lib dir when saved, sorted
has 'namespaces' => (
    is      => 'rw',
    isa     => 'ArrayRef[Str]',
    default => sub { [] },
);

# The .perlcrc in $dir, validated, or an empty one when there is none
sub load {
    my ( $class, $dir ) = @_;

    return $class->FROM_HASH( $class->_read_yaml( $dir->child($BASENAME) ), $dir );
}

# Where loaded from and saved to
sub path {
    my $self = shift;

    return $self->dir->child($BASENAME);
}

# The command line, which the config options act on
sub cli_initial {
    return App::perlc->instance->cli_initial;
}

# The names of the config options, sorted
sub config_options {
    my $self = shift;

    return $self->custom_options->names;
}

# The description of the config option $name
sub config_option_description {
    my ( $self, $name ) = @_;

    return $self->custom_options->get($name)->description;
}

# The savable CLI object of the defaults of the config option $name
sub config_option_cli {
    my ( $self, $name ) = @_;

    return $self->custom_options->get($name)->default_cli;
}

# How namespaces saved differ from those observed in dir, or nothing.  None
# without .perlcrc: nothing saved to be out of date.
sub namespace_difference {
    my $self = shift;

    return if !$self->path->exists;

    my @saved    = @{ $self->namespaces };
    my @observed = namespaces_in_lib_dir( $self->dir );

    my %is_saved    = map { $_ => 1 } @saved;
    my %is_observed = map { $_ => 1 } @observed;

    my @unsaved = grep { !$is_saved{$_} } @observed;
    my @absent  = grep { !$is_observed{$_} } @saved;

    return if !@unsaved && !@absent;

    return 'it saves no namespaces' if !@saved;

    my @differences;

    if (@unsaved) {
        push @differences, 'it does not save the namespaces: ' . join ', ', @unsaved;
    }

    if (@absent) {
        push @differences, 'it saves namespaces not there: ' . join ', ', @absent;
    }

    return join '; and ', @differences;
}

# True if the directory is a repository
sub is_in_dir {
    my ( $class, $dir ) = @_;

    return $dir->child($BASENAME)->exists;
}

# Every field, for the .perlcrc.  An empty field is left out, which FROM_HASH
# loads as empty.
sub TO_HASH {
    my $self = shift;

    my %hash;

    my $default_cli = $self->default_cli->TO_HASH;
    $hash{default_cli} = $default_cli if %$default_cli;

    $hash{custom_options} = $self->custom_options->TO_HASH if !$self->custom_options->is_empty;

    $hash{namespaces} = [ @{ $self->namespaces } ] if @{ $self->namespaces };

    return \%hash;
}

# The instance saved as $hash by TO_HASH in the .perlcrc in $dir.  An empty
# .perlcrc has nothing saved.
sub FROM_HASH {
    my ( $class, $hash, $dir ) = @_;

    my $path = $dir->child($BASENAME);

    if ( ref $hash ne 'HASH' ) {
        pod2usage( -msg => "$path must be a yaml hash", -verbose => 0 );
    }

    # Every attribute but dir is saved
    my %is_field = map { $_->name => 1 } grep { $_->name ne 'dir' } $class->meta->get_all_attributes;

    if ( my @unknown = grep { !$is_field{$_} } sort keys %$hash ) {
        pod2usage( -msg => "$path has unknown fields: @unknown", -verbose => 0 );
    }

    my $namespaces = $hash->{namespaces} // [];

    if ( ref $namespaces ne 'ARRAY' || any { ref || !defined || !/\A\w+(?:::\w+)*\z/x } @$namespaces ) {
        pod2usage( -msg => "$path must have namespaces as a list of package names", -verbose => 0 );
    }

    return $class->new(
        dir            => $dir,
        namespaces     => [ sort @$namespaces ],
        default_cli    => App::perlc::CLI->FROM_HASH( $hash->{default_cli}                       // {}, $path, 'default_cli' ),
        custom_options => App::perlc::Perlcrc::CustomOptions->FROM_HASH( $hash->{custom_options} // {}, $path, 'custom_options' ),
    );
}

# The .perlcrc at $path parsed as yaml, which FROM_HASH validates
sub _read_yaml {
    my ( $class, $path ) = @_;

    # Config file doesn't exist yet
    if ( !$path->exists ) {
        return {};
    }

    my $content = $path->slurp_utf8;

    # Empty file
    if ( $content =~ /\A\s*\z/ ) {
        return {};
    }

    my $documents = eval { CPAN::Meta::YAML->read_string($content) };

    if ( !$documents ) {
        ( my $error = $@ ) =~ s/[ ]at[ ]\S+[ ]line[ ]\d+[.]?\n?\z//x;
        pod2usage( -msg => "$path is not valid yaml: $error", -verbose => 0 );
    }

    # Only comments, such as the HEADER with nothing saved
    if ( !@$documents ) {
        return {};
    }

    if ( @$documents > 1 ) {
        pod2usage( -msg => "$path must be a yaml hash", -verbose => 0 );
    }

    return $documents->[0];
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
sub target_cli {
    my $self = shift;

    my $name = $self->option_name;

    return defined $name ? $self->config_option_cli($name) : $self->default_cli;
}

# The listing of the saved config, as command line options.  The repository
# wide defaults come first, followed by each config option as its custom
# option and description, with its own defaults indented beneath it.
sub format_config {
    my $self = shift;

    my @sections = ( $self->default_cli->format_savable );

    for my $name ( $self->config_options ) {
        push @sections, $self->format_option($name);
    }

    return join "\n", grep {length} @sections;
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

    return defined $name ? $self->format_option($name) : $self->default_cli->format_savable;
}

# The --config-option and --config-description only modify a config action
sub validate_config_options {
    my $self = shift;

    my $cli = $self->cli_initial;

    if ( 1 < grep { $cli->$_ } qw(config_add config_delete config_list) ) {
        pod2usage( -msg => 'Only one of --config-add, --config-delete, and --config-list may be given.', -verbose => 0 );
    }

    my $name = $self->option_name;

    if ( defined $name && !any { $cli->$_ } qw(config_add config_delete config_list) ) {
        pod2usage(
            -msg     => '--config-option requires one of --config-add, --config-delete, or --config-list.',
            -verbose => 0,
        );
    }

    if ( defined $cli->config_description && ( !defined $name || !$cli->config_add ) ) {
        pod2usage( -msg => '--config-description requires --config-add and --config-option.', -verbose => 0 );
    }

    return if !defined $name || $self->custom_options->is_saved($name);

    if ( !$cli->config_add ) {
        pod2usage( -msg => "--config-option $name is not saved", -verbose => 0 );
    }

    if ( my $error = $self->custom_options->name_error($name) ) {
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
            $self->custom_options->delete($name);
            $self->save;
            print $self->format_config;
            exit 0;
        }

        $self->validate_savable_options('--config-delete');
        $self->target_cli->remove_cli($cli);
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

    # No savable options are required, so that a bare --config-add creates
    # the .perlcrc, marking the directory as a repository, and a config
    # option may be given only its description.
    if ( defined $name ) {
        if ( $self->custom_options->is_saved($name) ) {
            my $option = $self->custom_options->get($name);
            $option->description( $cli->config_description ) if defined $cli->config_description;
        } else {
            # validate_config_options requires a new config option to have a description
            $self->custom_options->set(
                $name => App::perlc::Perlcrc::ConfigOption->new( description => $cli->config_description ) );
        }
    }

    $self->namespaces( [ namespaces_in_lib_dir( $self->dir ) ] );
    $self->target_cli->merge_cli($cli);
    $self->save;
    print $self->format_target;
    exit 0;
}

# Write every field to the .perlcrc after the HEADER, which is all there is
# when nothing is saved, rather than an empty yaml hash
sub save {
    my $self = shift;

    my $hash = $self->TO_HASH;

    $self->path->spew_utf8( $self->HEADER . ( %$hash ? CPAN::Meta::YAML->new($hash)->write_string : '' ) );

    return;
}

__PACKAGE__->meta->make_immutable;

1;

__END__
