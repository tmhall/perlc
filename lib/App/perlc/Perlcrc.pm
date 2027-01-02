package App::perlc::Perlcrc;

use strict;
use warnings;

use YAML::Tiny ();

use App::perlc::CLI;
use App::perlc::LibEntry;
use App::perlc::OO;
use App::perlc::Path;
use App::perlc::Perlcrc::CustomOption;
use App::perlc::Perlcrc::CustomOptions;
use App::perlc::UsageError;
use App::perlc::Util qw(
    any
    whole_word_regex
);

# Lib dir's .perlcrc, in its parent or in it: marks it for perlc to find, holds
# defaults saved with perlc config add.
#
# Defaults: a CLI object with only Savable options given, saved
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

# ------------------------------------------------------------------------------
# Class methods

# Top of every .perlcrc, for anyone who finds it.  Each save rewrites the whole
# file, so the only comment kept.
sub HEADER {
    return <<'END';
# The perlc configuration for the lib directory.  Relative paths are
# relative to it.  Comments added here are not kept.  See perldoc perlc.
END
}

# For a lib dir without one: empty, for perlc config add to fill and save.  In the
# parent, if perlc would find it there
sub new_for_lib_dir {
    my ( $class, $lib_path ) = @_;

    my $perlcrc = $class->new( dir => $lib_path );

    if ( $perlcrc->_would_be_found_in_parent ) {
        $perlcrc->move_to_parent;
    }

    return $perlcrc;
}

# ------------------------------------------------------------------------------
# Fields

# Dir the .perlcrc is in: its lib dir, or that one's parent.  Told, never searched
# for: see App::perlc::LibCandidate.  Not saved
has dir => (
    writable => 1,
    required => 1,
);

# Path of the file loaded, which save replaces; undef if none.  Not saved
has saved_path => ( writable => 1 );

# Lib dir the .perlcrc configures, by its name in dir, or . for dir itself.  One
# that names none, as saved before perlc 0.062, is for dir itself
has lib_dir => (
    writable => 1,
    default  => sub {'.'},
);

# Saved fields, set together on load.  Objects built lazily: a Perlcrc made
# only for its path, as when searching for lib dirs, never builds them, and load
# sets them before they are built

# Lib dir's defaults
has default_cli => (
    writable => 1,
    default  => sub { App::perlc::CLI->new( is_savable => 1 ) },
);

# Custom options, keyed by name
has custom_options => (
    writable => 1,
    default  => sub { App::perlc::Perlcrc::CustomOptions->new },
);

# Namespaces of the lib dir when saved, sorted
has namespaces => (
    writable => 1,
    default  => sub { [] },
);

# ------------------------------------------------------------------------------
# Instance methods

# Where loaded from and saved to
sub path {
    my $self = shift;

    return $self->dir->child($BASENAME);
}

# Path of the lib dir, from lib_dir and where the file is
sub lib_path {
    my $self = shift;

    my $lib_path = $self->is_in_lib_dir ? $self->dir : $self->dir->child( $self->lib_dir );

    return $lib_path;
}

# True if the file is, or would be, in the lib dir, not its parent
sub is_in_lib_dir {
    my $self = shift;

    return $self->lib_dir eq '.';
}

sub is_saved {
    my $self = shift;

    return defined $self->saved_path;
}

# For save to write it in the lib dir
sub move_to_lib_dir {
    my $self = shift;

    $self->dir( $self->lib_path );
    $self->lib_dir('.');

    return;
}

# For save to write it in the lib dir's parent, naming the lib dir
sub move_to_parent {
    my $self = shift;

    return if !$self->is_in_lib_dir;

    my $lib_path = $self->lib_path;

    if ( !$self->_would_be_found_in_parent ) {
        App::perlc::UsageError->throw("--config-in-parent: perlc never searches above $lib_path, so would not find the .perlcrc");
    }

    $self->dir( $lib_path->parent );
    $self->lib_dir( $lib_path->basename );

    return;
}

sub _would_be_found_in_parent {
    my $self = shift;

    require App::perlc::LibCandidate;    # which loads this module

    return App::perlc::LibCandidate->is_parent_searched( $self->lib_path );
}

# Command line the custom options act on
sub cli_initial {
    require App::perlc;

    return App::perlc->instance->cli_initial;
}

# How saved namespaces differ from those observed in the lib dir, or nothing.  None
# without .perlcrc: nothing saved to be out of date.  Observed as finely as
# saved, so App::perlc saved is there beside App::Ack.
sub namespace_difference {
    my $self = shift;

    return if !$self->is_saved;

    my @saved    = @{ $self->namespaces };
    my @observed = App::perlc::LibEntry->new( lib_dir => $self->lib_path )->namespaces( as_finely_as => \@saved );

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

# Every saved field, for .perlcrc; empty ones left out, loaded as empty by load
sub TO_HASH {
    my $self = shift;

    my %hash = ( lib_dir => $self->lib_dir );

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

    if ( $path->exists ) {
        $self->saved_path($path);
    }

    if ( ref $hash ne 'HASH' ) {
        App::perlc::UsageError->throw("$path must be a yaml hash");
    }

    my %is_field = map { $_ => 1 } qw(custom_options default_cli lib_dir namespaces);

    if ( my @unknown = grep { !$is_field{$_} } sort keys %$hash ) {
        App::perlc::UsageError->throw("$path has unknown fields: @unknown");
    }

    my $lib_dir = exists $hash->{lib_dir} ? $hash->{lib_dir} : '.';

    if ( ref $lib_dir || !defined $lib_dir || $lib_dir eq '..' || $lib_dir !~ m{\A[^/\\]+\z} ) {
        App::perlc::UsageError->throw("$path must have lib_dir as the name of a directory beside it, or . for its own");
    }

    if ( $lib_dir ne '.' && !$self->dir->child($lib_dir)->is_dir ) {
        App::perlc::UsageError->throw(
            "$path is for the lib directory $lib_dir, which is gone.\n"    #
                . 'Delete the file if it is out of date'
        );
    }

    my $namespaces = $hash->{namespaces} || [];

    # grep, not List::Util's any: $_ seemed lost here on Perl 5.14 (#484)
    my @malformed_namespaces
        = ref $namespaces eq 'ARRAY'
        ? grep { ref || !defined || !/\A\w+(?:::\w+)*\z/x } @$namespaces
        : ();

    if ( ref $namespaces ne 'ARRAY' || @malformed_namespaces ) {
        App::perlc::UsageError->throw("$path must have namespaces as a list of package names");
    }

    # Each validated before any set, so a badly formed .perlcrc sets none
    my $default_cli    = App::perlc::CLI->FROM_HASH( $hash->{default_cli}                       || {}, $path, 'default_cli' );
    my $custom_options = App::perlc::Perlcrc::CustomOptions->FROM_HASH( $hash->{custom_options} || [], $path, 'custom_options' );

    $self->lib_dir($lib_dir);
    $self->namespaces( [ sort @$namespaces ] );
    $self->default_cli($default_cli);
    $self->custom_options($custom_options);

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

    my $documents = eval { YAML::Tiny->read_string($content) };

    if ( !$documents ) {
        ( my $error = $@ ) =~ s/[ ]at[ ]\S+[ ]line[ ]\d+[.]?\n?\z//x;
        App::perlc::UsageError->throw("$path is not valid yaml: $error");
    }

    # Only comments, such as the HEADER with nothing saved
    if ( !@$documents ) {
        return {};
    }

    if ( @$documents > 1 ) {
        App::perlc::UsageError->throw("$path must be a yaml hash");
    }

    return $documents->[0];
}

# True if $string holds the value token of the custom option perlc config add
# saves to, given or saved
sub does_string_hold_value_token_being_added {
    my ( $self, $string ) = @_;

    my $cli = $self->cli_initial;

    return 0 if !$cli->is_config_action('add');

    my $name = $cli->custom_option_name;
    return 0 if !defined $name;

    my $value_token = $cli->custom_option_value_token;

    if ( !defined $value_token && $self->custom_options->is_saved($name) ) {
        $value_token = $self->custom_options->get($name)->value_token;
    }

    return 0 if !defined $value_token;

    my $value_token_regex            = whole_word_regex($value_token);
    my $does_string_hold_value_token = $string =~ $value_token_regex;

    return $does_string_hold_value_token;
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
    ( my $indented_default = $custom_option->default_cli->format_savable ) =~ s/^(?=.)/    /mg;
    $output .= $indented_default;

    return $output;
}

# perlc config's action, and its name: a saved custom option, or a new one to
# add.  Needs only the first pass
sub validate_config_words {
    my $self = shift;

    my $cli    = $self->cli_initial;
    my $action = $cli->config_action;
    my $name   = $cli->custom_option_name;

    return if !defined $action;

    if ( !any { $action eq $_ } App::perlc::CLI::CONFIG_ACTIONS() ) {
        App::perlc::UsageError->throw("Unknown config action: $action.  It may be add, delete or list.");
    }

    if ( defined $name && !$self->custom_options->is_saved($name) ) {
        $self->_validate_new_custom_option;
    }

    return;
}

# The rest of perlc config's command line, from the second pass, and the options
# only config add takes, given anywhere
sub validate_config_command {
    my $self = shift;

    my $cli = $self->cli_initial;

    if ( $cli->is_config_action('add') || $cli->is_config_action('delete') ) {
        $cli->validate_only_savable( allow_global_and_config_add_only => 1 );
    }

    # Given even without perlc config
    $cli->validate_config_add_only;

    if ( defined $cli->description && !defined $cli->custom_option_name ) {
        App::perlc::UsageError->throw('--description is only for perlc config add <name>.');
    }

    if ( $cli->config_in_lib && $cli->config_in_parent ) {
        App::perlc::UsageError->throw('Give --config-in-lib or --config-in-parent, not both.');
    }

    if ( $cli->is_config_action('add') ) {
        $self->_validate_option_value_token;
    }

    return;
}

# Custom option not saved yet: only add creates one, with a valid name and a
# --description.  Else maybe a mistyped built-in option, so the error says both
sub _validate_new_custom_option {
    my $self = shift;

    my $cli  = $self->cli_initial;
    my $name = $cli->custom_option_name;

    if ( !$cli->is_config_action('add') ) {
        App::perlc::UsageError->throw("--$name is neither a perlc option nor a saved custom option.");
    }

    if ( my $error = App::perlc::Perlcrc::CustomOption->name_error($name) ) {
        App::perlc::UsageError->throw("The custom option $name $error.");
    }

    if ( !defined $cli->description ) {
        App::perlc::UsageError->throw(
            "--$name is neither a perlc option nor a saved custom option.  To add it, give a --description.");
    }

    return;
}

# perlc config add's value token, if given: an all-caps word, set only when its
# custom option is created (the same one again is fine, as when rerun), and
# used by an option saved behind it, so a mistyped one is caught
sub _validate_option_value_token {
    my $self = shift;

    my $cli         = $self->cli_initial;
    my $name        = $cli->custom_option_name;
    my $value_token = $cli->custom_option_value_token;
    return if !defined $value_token;

    if ( my $error = App::perlc::Perlcrc::CustomOption->value_token_error($value_token) ) {
        App::perlc::UsageError->throw("In $name=$value_token, the value token $error.");
    }

    # Defaults as saved once added
    my $default_cli_after_add = App::perlc::CLI->new( is_savable => 1 );

    if ( $self->custom_options->is_saved($name) ) {
        my $custom_option = $self->custom_options->get($name);

        if ( ( my $saved_flag = $custom_option->flag ) ne "$name=$value_token" ) {
            App::perlc::UsageError->throw(
                "The custom option $name is saved as --$saved_flag.  To change that, delete it and add it again.");
        }

        $default_cli_after_add->merge_cli( $custom_option->default_cli );
    }

    $default_cli_after_add->merge_cli($cli);

    # Before plugins check a mistyped token as a literal value
    if ( !$default_cli_after_add->holds_word($value_token) ) {
        App::perlc::UsageError->throw("No option saved behind --$name=$value_token uses $value_token.");
    }

    return;
}

# Act on .perlcrc alone, so before its contents are validated: a saved --ignore
# no longer existing must still be deletable
sub process_config_list_and_delete {
    my $self = shift;

    my $cli = $self->cli_initial;

    if ( $cli->is_config_action('list') ) {
        print defined $cli->custom_option_name ? $self->format_option( $cli->custom_option_name ) : $self->format_config;
        exit 0;
    }

    if ( $cli->is_config_action('delete') ) {
        my $name = $cli->custom_option_name;

        # No options to delete: only the whole custom option can go
        if ( !$cli->specified_savable_options ) {
            if ( !defined $name ) {
                App::perlc::UsageError->throw( 'perlc config delete needs a custom option name, or at least one of: '
                        . join( ', ', map { '--' . $_->option_name } $cli->meta->savable_options ) );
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

    if ( $cli->config_in_lib ) {
        $self->move_to_lib_dir;
    } elsif ( $cli->config_in_parent ) {
        $self->move_to_parent;
    }

    # Saved even without options: bare config add creates the .perlcrc,
    # marking dir for perlc to find
    $self->namespaces( [ App::perlc::LibEntry->new( lib_dir => $self->lib_path )->namespaces ] );

    if ( defined( my $name = $cli->custom_option_name ) ) {
        # Custom option: created, or given only a new description
        if ( !$self->custom_options->is_saved($name) ) {
            # validate_config_command requires a new custom option to have a description
            $self->custom_options->add(
                App::perlc::Perlcrc::CustomOption->new(
                    name        => $name,
                    description => $cli->description,
                    value_token => $cli->custom_option_value_token,
                )
            );
        } elsif ( defined $cli->description ) {
            $self->custom_options->get($name)->description( $cli->description );
        }

        my $custom_option = $self->custom_options->get($name);
        $custom_option->default_cli->merge_cli($cli);

        $self->save;
        print $self->format_option($name);

    } else {
        $self->default_cli->merge_cli($cli);
        $self->save;
        print $self->default_cli->format_savable;
    }

    exit 0;
}

# Every saved field after the HEADER, in place of the file loaded, if any
sub save {
    my $self = shift;

    my $is_moving = $self->is_saved && $self->saved_path ne $self->path;

    if ( $self->path->exists && ( $is_moving || !$self->is_saved ) ) {
        my $other = App::perlc::Perlcrc->new( dir => $self->dir )->load;

        App::perlc::UsageError->throw( "@{[ $other->path ]} is already for the lib directory @{[ $other->lib_path ]}.\n"
                . "To save one in @{[ $self->lib_path ]}, give --config-in-lib" );
    }

    $self->path->spew_utf8( $self->HEADER . YAML::Tiny->new( $self->TO_HASH )->write_string );

    # Only once written, so a failure loses nothing
    if ($is_moving) {
        $self->saved_path->remove;
    }

    return;
}

1;

__END__
