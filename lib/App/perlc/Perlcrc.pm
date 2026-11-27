package App::perlc::Perlcrc;

use strict;
use warnings;

use CPAN::Meta::YAML ();
use List::Util qw(any);
use Moose;
use Pod::Usage qw(pod2usage);

# Circular: App::perlc also uses this package; only needed at runtime
use App::perlc ();
use App::perlc::CLI;
use App::perlc::LibEntry;
use App::perlc::Perlcrc::CustomOption;
use App::perlc::Perlcrc::CustomOptions;
use App::perlc::Util qw(whole_word_regex);

use namespace::autoclean;

# Lib dir's .perlcrc: marks dir for perlc to find, holds defaults saved with
# perlc config add.  Defaults: a CLI object with only Savable options given, saved
# as yaml, each array element on its own line, so git history shows when each
# was added.
#
# Also saves its lib dir's namespaces, as App::perlc::LibEntry namespaces works them out
# (App::perlc, not App).  Saved by perlc config add, never edited by hand.  Differing
# from those observed now: out of date, or in wrong dir:
#
#     namespaces:
#       - App::perlc
#
# Custom options saved with perlc config add <name>: an
# App::perlc::Perlcrc::CustomOptions, each a CustomOption with description and
# own savable CLI object, merged only when its custom option is given:
#
#     custom_options:
#       -
#         default_cli:
#           ignore:
#             - Soap::
#         description: Skip the slow Soap modules
#         name: no-soap
#
# Saved with perlc config add <name>=<TOKEN>, one takes a value, filled in for
# its value_token: see App::perlc::Perlcrc::CustomOption.
#
# Each class serializes its own fields: TO_HASH saves, FROM_HASH loads and
# validates, so the file holds only plain yaml, not object internals.  No
# FROM_HASH here: parts are built from their piece of the hash, but this is
# the file itself, so created for its dir, empty, then load reads, validates
# and sets every saved field together; saved together.  Changes to the
# defaults go to the default CLI object in place via merge_cli or remove_cli,
# which validate the command line against it, then saved.

my $BASENAME = '.perlcrc';

# Top of every .perlcrc, for anyone who finds it.  Each save rewrites the whole
# file, so the only comment kept.
sub HEADER {
    return <<'END';
# The perlc configuration for this lib directory, which also marks it
# as one for perlc to find from outside.  Comments added here are
# not kept.  See perldoc perlc.
END
}

# Dir holding the .perlcrc; not saved
has 'dir' => (
    is       => 'ro',
    isa      => 'Path::Tiny',
    required => 1,
);

# Saved fields, set together on load.  Objects built lazily: a Perlcrc made
# only for its path, as when searching for lib dirs, never builds them, and load
# sets them before they are built

# Lib dir's defaults
has 'default_cli' => (
    is      => 'ro',
    isa     => 'App::perlc::CLI',
    lazy    => 1,
    writer  => '_set_default_cli',
    default => sub { App::perlc::CLI->new( is_savable => 1 ) },
);

# Custom options, keyed by name
has 'custom_options' => (
    is      => 'ro',
    isa     => 'App::perlc::Perlcrc::CustomOptions',
    lazy    => 1,
    writer  => '_set_custom_options',
    default => sub { App::perlc::Perlcrc::CustomOptions->new },
);

# Namespaces of the lib dir when saved, sorted
has 'namespaces' => (
    is      => 'rw',
    isa     => 'ArrayRef[Str]',
    default => sub { [] },
);

# Where loaded from and saved to
sub path {
    my $self = shift;

    return $self->dir->child($BASENAME);
}

# Command line the custom options act on
sub cli_initial {
    return App::perlc->instance->cli_initial;
}

# How saved namespaces differ from those observed in dir, or nothing.  None
# without .perlcrc: nothing saved to be out of date.  Observed as finely as
# saved, so App::perlc saved is there beside App::Ack.
sub namespace_difference {
    my $self = shift;

    return if !$self->path->exists;

    my @saved    = @{ $self->namespaces };
    my @observed = App::perlc::LibEntry->new( lib_dir => $self->dir )->namespaces( as_finely_as => \@saved );

    my %is_saved    = map { $_ => 1 } @saved;
    my %is_observed = map { $_ => 1 } @observed;

    my @unsaved = grep { !$is_saved{$_} } @observed;
    my @absent  = grep { !$is_observed{$_} } @saved;

    return if !@unsaved && !@absent;

    return 'it saves no namespaces' if !@saved;

    # What the dir holds that the .perlcrc is not for, and the reverse
    my @differences;

    if (@unsaved) {
        push @differences, 'also holds ' . _format_first_few_names(@unsaved);
    }

    if (@absent) {
        push @differences, 'does not hold ' . _format_first_few_names(@absent);
    }

    my $saved_names          = _format_first_few_names(@saved);
    my $namespace_difference = "it is for $saved_names, but the directory " . join ', and ', @differences;

    return $namespace_difference;
}

# First few of @names, then how many more: a shared site lib holds dozens
sub _format_first_few_names {
    my @names = @_;

    my $max_listed = 5;

    my @listed
        = @names > $max_listed
        ? ( @names[ 0 .. $max_listed - 1 ], scalar( @names - $max_listed ) . ' more' )
        : @names;

    # A, B and C
    my $first_few_names
        = @listed == 1
        ? $listed[0]
        : join( ', ', @listed[ 0 .. $#listed - 1 ] ) . " and $listed[-1]";

    return $first_few_names;
}

# Every field, for .perlcrc; empty ones left out, loaded as empty by load
sub TO_HASH {
    my $self = shift;

    my %hash;

    my $default_cli = $self->default_cli->TO_HASH;
    $hash{default_cli} = $default_cli if %$default_cli;

    $hash{custom_options} = $self->custom_options->TO_HASH if !$self->custom_options->is_empty;

    $hash{namespaces} = [ @{ $self->namespaces } ] if @{ $self->namespaces };

    return \%hash;
}

# Fields saved in the .perlcrc at path, validated; left empty if none.  Returns
# self, for new( dir => $dir )->load.  Badly formed: dies naming file
sub load {
    my $self = shift;

    my $path = $self->path;
    my $hash = $self->_read_yaml;

    if ( ref $hash ne 'HASH' ) {
        die "$path must be a yaml hash\n";
    }

    # Every attribute but dir is saved
    my %is_field = map { $_->name => 1 } grep { $_->name ne 'dir' } $self->meta->get_all_attributes;

    if ( my @unknown = grep { !$is_field{$_} } sort keys %$hash ) {
        die "$path has unknown fields: @unknown\n";
    }

    my $namespaces = $hash->{namespaces} // [];

    if ( ref $namespaces ne 'ARRAY' || any { ref || !defined || !/\A\w+(?:::\w+)*\z/x } @$namespaces ) {
        die "$path must have namespaces as a list of package names\n";
    }

    # Each validated before any set, so a badly formed .perlcrc sets none
    my $default_cli    = App::perlc::CLI->FROM_HASH( $hash->{default_cli}                       // {}, $path, 'default_cli' );
    my $custom_options = App::perlc::Perlcrc::CustomOptions->FROM_HASH( $hash->{custom_options} // [], $path, 'custom_options' );

    $self->namespaces( [ sort @$namespaces ] );
    $self->_set_default_cli($default_cli);
    $self->_set_custom_options($custom_options);

    return $self;
}

# .perlcrc at path parsed as yaml, for load to validate
sub _read_yaml {
    my $self = shift;

    my $path = $self->path;

    # No .perlcrc yet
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
        die "$path is not valid yaml: $error\n";
    }

    # Only comments, such as the HEADER with nothing saved
    if ( !@$documents ) {
        return {};
    }

    if ( @$documents > 1 ) {
        die "$path must be a yaml hash\n";
    }

    return $documents->[0];
}

# Custom option perlc config acts on, or undef for the lib dir's defaults: the
# name before any =
sub option_name {
    my $self = shift;

    my $name_and_value_token = $self->cli_initial->custom_option // return;
    my ($option_name)        = split /=/, $name_and_value_token, 2;

    return $option_name;
}

# Value token after the = in the custom option perlc config acts on, or undef
sub option_value_token {
    my $self = shift;

    my $name_and_value_token = $self->cli_initial->custom_option // return;
    my ( undef, $option_value_token ) = split /=/, $name_and_value_token, 2;

    return $option_value_token;
}

# True if $string holds the value token of the custom option perlc config add
# saves to, given or saved
sub does_string_hold_value_token_being_added {
    my ( $self, $string ) = @_;

    return 0 if !$self->cli_initial->is_config_action('add');

    my $name        = $self->option_name // return 0;
    my $value_token = $self->option_value_token;

    if ( !defined $value_token && $self->custom_options->is_saved($name) ) {
        $value_token = $self->custom_options->get($name)->value_token;
    }

    return 0 if !defined $value_token;

    my $value_token_regex = whole_word_regex($value_token);

    return scalar $string =~ $value_token_regex;
}

# Saved config listed as command line options: lib dir's defaults first, then
# each custom option with its description, its defaults indented
sub format_config {
    my $self = shift;

    my @sections = ( $self->default_cli->format_savable );

    for my $name ( $self->custom_options->names ) {
        push @sections, $self->format_option($name);
    }

    return join "\n", grep {length} @sections;
}

# Listing of custom option $name
sub format_option {
    my ( $self, $name ) = @_;

    my $custom_option = $self->custom_options->get($name);

    my $output = sprintf "--%s  # %s\n", $custom_option->flag, $custom_option->description;
    $output .= $custom_option->default_cli->format_savable =~ s/^(?=.)/    /mgr;

    return $output;
}

# perlc config's words, and --description, which only config add <name> takes
sub validate_config_command {
    my $self = shift;

    my $cli    = $self->cli_initial;
    my $action = $cli->config_action;
    my $name   = $self->option_name;

    if ( defined $action && !any { $action eq $_ } App::perlc::CLI::CONFIG_ACTIONS() ) {
        pod2usage( -msg => "Unknown config action: $action.  It may be add, delete or list.", -verbose => 0 );
    }

    # Unknown options are custom options, which only the compile check takes
    if ( defined $action && ( my @extra_argv = @{ $cli->extra_argv || [] } ) ) {
        my $unknown_arguments = join '', map {"Unknown argument: $_\n"} @extra_argv;

        # Name given as the option: config add --no-soap
        my $name_hint = '';

        if ( !defined $name ) {
            if ( my ($dashed_name) = map {/\A--?([a-zA-Z0-9][\w-]*(?:=\w+)?)\z/x} @extra_argv ) {
                $name_hint
                    = "A custom option is named without dashes, right after the action: perlc config $action $dashed_name\n";
            }
        }

        pod2usage( -msg => $unknown_arguments . $name_hint, -verbose => 0 );
    }

    if ( $cli->is_config_action('add') || $cli->is_config_action('delete') ) {
        $cli->validate_only_savable( allow_global_and_config_only => 1 );
    }

    if ( defined $cli->description && !( $cli->is_config_action('add') && defined $name ) ) {
        pod2usage( -msg => '--description is only for perlc config add <name>.', -verbose => 0 );
    }

    # Custom option not saved yet: only add creates one
    if ( defined $name && !$self->custom_options->is_saved($name) ) {
        if ( !$cli->is_config_action('add') ) {
            pod2usage( -msg => "The custom option $name is not saved.", -verbose => 0 );
        }

        if ( my $error = App::perlc::Perlcrc::CustomOption->name_error($name) ) {
            pod2usage( -msg => "The custom option $name $error.", -verbose => 0 );
        }

        if ( !defined $cli->description ) {
            pod2usage( -msg => "The custom option $name is new, so needs a --description.", -verbose => 0 );
        }
    }

    $self->validate_option_value_token if $cli->is_config_action('add');

    return;
}

# perlc config add's value token, if given: an all-caps word, and set only when
# its custom option is created; the same one again is fine, as when rerun
sub validate_option_value_token {
    my $self = shift;

    my $name        = $self->option_name;
    my $value_token = $self->option_value_token // return;

    if ( my $error = App::perlc::Perlcrc::CustomOption->value_token_error($value_token) ) {
        pod2usage( -msg => "In $name=$value_token, the value token $error.", -verbose => 0 );
    }

    if ( $self->custom_options->is_saved($name) ) {
        if ( ( my $saved_flag = $self->custom_options->get($name)->flag ) ne "$name=$value_token" ) {
            pod2usage(
                -msg     => "The custom option $name is saved as --$saved_flag.  To change that, delete it and add it again.",
                -verbose => 0,
            );
        }
    }

    return;
}

# Act on .perlcrc alone, so before its contents are validated: a saved --ignore
# no longer existing must still be deletable
sub process_config_list_and_delete {
    my $self = shift;

    my $cli = $self->cli_initial;

    $self->validate_config_command;

    if ( $cli->is_config_action('list') ) {
        print defined $self->option_name ? $self->format_option( $self->option_name ) : $self->format_config;
        exit 0;
    }

    if ( $cli->is_config_action('delete') ) {
        my $name = $self->option_name;

        # No options to delete: only the whole custom option can go
        if ( !$cli->specified_savable_options ) {
            if ( !defined $name ) {
                pod2usage(
                    -msg => 'perlc config delete needs a custom option name, or at least one of: '
                        . join( ', ', map { '--' . $_->option_name } $cli->meta->savable_options ),
                    -verbose => 0,
                );
            }

            $self->custom_options->remove($name);
            $self->save;
            print $self->format_config;
            exit 0;
        }

        if ( defined $name ) {
            my $custom_option = $self->custom_options->get($name);
            $custom_option->default_cli->remove_cli($cli);

            $self->save;
            print $self->format_option($name);
        } else {
            $self->default_cli->remove_cli($cli);
            $self->save;
            print $self->default_cli->format_savable;
        }

        exit 0;
    }

    return;
}

# For perlc config add, after processing ignores and plugins validates the
# options, so nothing invalid is saved
sub process_config_add {
    my $self = shift;

    my $cli = $self->cli_initial;

    return if !$cli->is_config_action('add');

    # Saved even without options: bare config add creates the .perlcrc,
    # marking dir for perlc to find
    $self->namespaces( [ App::perlc::LibEntry->new( lib_dir => $self->dir )->namespaces ] );

    if ( defined( my $name = $self->option_name ) ) {
        # Custom option: created, or given only a new description
        if ( !$self->custom_options->is_saved($name) ) {
            # validate_config_command requires a new custom option to have a description
            $self->custom_options->add(
                App::perlc::Perlcrc::CustomOption->new(
                    name        => $name,
                    description => $cli->description,
                    value_token => $self->option_value_token,
                )
            );
        } elsif ( defined $cli->description ) {
            $self->custom_options->get($name)->description( $cli->description );
        }

        my $custom_option = $self->custom_options->get($name);
        my $value_token   = $self->option_value_token;

        $custom_option->default_cli->merge_cli($cli);

        # A value token named is used, so a mistyped one is caught
        if ( defined $value_token && !$custom_option->uses_value_token ) {
            pod2usage( -msg => "No option saved behind --$name=$value_token uses $value_token.", -verbose => 0 );
        }

        $self->save;
        print $self->format_option($name);

    } else {
        $self->default_cli->merge_cli($cli);
        $self->save;
        print $self->default_cli->format_savable;
    }

    exit 0;
}

# Every field after the HEADER, which is all there is when nothing saved, not
# an empty yaml hash
sub save {
    my $self = shift;

    my $hash = $self->TO_HASH;

    $self->path->spew_utf8( $self->HEADER . ( %$hash ? CPAN::Meta::YAML->new($hash)->write_string : '' ) );

    return;
}

__PACKAGE__->meta->make_immutable;

1;

__END__
