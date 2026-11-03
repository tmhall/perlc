package MyCompileCheck::Perlcrc;

use strict;
use warnings;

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
# A change to the defaults is built as a new CLI object with add_savable or
# subtract_savable, so that it can be validated before it is saved.

my $BASENAME = '.perlcrc';

has 'path' => (
    is      => 'ro',
    isa     => 'Path::Tiny',
    lazy    => 1,
    default => sub { MyCompileCheck->instance->repository_path->child($BASENAME) },
);

has 'default' => (
    is      => 'ro',
    isa     => 'MyCompileCheck::CLI',
    lazy    => 1,
    builder => '_build_default',
    writer  => '_set_default',
);

# True if the directory is a repository
sub is_in_dir {
    my ( $class, $dir ) = @_;

    return $dir->child($BASENAME)->exists;
}

# An empty .perlcrc has no defaults
sub _build_default {
    my $self = shift;

    my $perlcrc = $self->path;
    my $content = $perlcrc->slurp_utf8;

    my $documents = eval { CPAN::Meta::YAML->read_string($content) };

    if ( !$documents ) {
        ( my $error = $@ ) =~ s/ at \S+ line \d+\.?\n?\z//;
        pod2usage( -msg => "$perlcrc is not valid yaml: $error", -verbose => 0 );
    }

    my $fields = $content =~ /\S/ ? $documents->[0] : {};

    if ( @$documents > 1 || ref $fields ne 'HASH' || ref( $fields->{default} // {} ) ne 'HASH' ) {
        pod2usage( -msg => "$perlcrc must be a yaml hash, with default as a yaml hash", -verbose => 0 );
    }

    my $saved = $fields->{default} // {};

    my %attr_for_name = map { $_->name => $_ } MyCompileCheck::CLI->savable_attributes;

    for my $name ( sort keys %$saved ) {
        my $attr = $attr_for_name{$name}
            or pod2usage( -msg => "$perlcrc has default $name, which cannot be saved", -verbose => 0 );

        if ( !$attr->type_constraint->check( $saved->{$name} ) ) {
            pod2usage( -msg => "$perlcrc has an invalid value for default $name", -verbose => 0 );
        }
    }

    return MyCompileCheck::CLI->new( %$saved, is_savable => 1 );
}

# The command line, which the config options act on
sub cli {
    return MyCompileCheck->instance->cli_initial;
}

# These act on the .perlcrc alone, so they come before anything saved in it is
# validated, as a saved --ignore that no longer exists must still be deletable.
sub process_config_list_and_delete {
    my $self = shift;

    my $cli = $self->cli;

    if ( 1 < grep { $cli->$_ } qw(config_add config_delete config_list) ) {
        pod2usage( -msg => 'Only one of --config-add, --config-delete, and --config-list may be given.', -verbose => 0 );
    }

    if ( $cli->config_list ) {
        print $self->default->format_savable;
        exit 0;
    }

    if ( $cli->config_delete ) {
        $self->validate_savable_options('--config-delete');
        $self->save( $self->default->subtract_savable($cli) );
        print $self->default->format_savable;
        exit 0;
    }

    return;
}

# The config $option must be given at least one savable option
sub validate_savable_options {
    my ( $self, $option ) = @_;

    my $cli = $self->cli;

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

    my $cli = $self->cli;

    return if !$cli->config_add;

    $self->validate_savable_options('--config-add');
    $self->save( $self->default->add_savable($cli) );
    print $self->default->format_savable;
    exit 0;
}

# The path is where this is saved, so it is not part of it
sub TO_HASH {
    my $self = shift;

    return { default => $self->default->TO_HASH };
}

sub save {
    my ( $self, $default ) = @_;

    $self->_set_default($default);

    $self->path->spew_utf8( CPAN::Meta::YAML->new( $self->TO_HASH )->write_string );

    return;
}

__PACKAGE__->meta->make_immutable;

1;

__END__
