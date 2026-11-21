package App::perlc::Plugin::IsolatedNamespace;

use strict;
use warnings;

use App::perlc::RelativeFile;
use App::perlc::Util qw(perl_file_to_pkg);

use parent 'App::perlc::Plugin';

# Each config a namespace in lib dir the rest mustn't use, such as a QA dir only
# for QA scripts, or one microservice's code.  Checked after others in its dir;
# anything in it already loaded by other code is an error.

sub new {
    my $class = shift;

    my $plugin = $class->SUPER::new;

    # Dir of each isolated App::perlc::RelativeFile, as a set
    $plugin->{is_isolated_file} = {};

    return $plugin;
}

# Validated as each added (a RelativeFile must exist).  Always a namespace:
# Foo::QA is Foo::QA::, Foo/QA is Foo/QA/; a .pm file is an error
sub add_config {
    my ( $self, $isolated ) = @_;

    my $relative_file = App::perlc::RelativeFile->new(
        option       => '--isolated-namespace',
        value        => $isolated,
        is_namespace => 1,
    );

    $self->{is_isolated_file}{ $relative_file->file } = 1;

    return $self->SUPER::add_config($isolated);
}

# Ahead of other orderings, as isolation is a requirement
sub sort_priority {
    return 100;
}

# Isolated sort after others in same dir
sub on_sort {
    my ( $self, $relative_file_a, $relative_file_b ) = @_;

    my $is_isolated = $self->{is_isolated_file};

    return ( $is_isolated->{ $relative_file_a->file } ? 1 : 0 ) <=> ( $is_isolated->{ $relative_file_b->file } ? 1 : 0 );
}

# Nothing in an isolated namespace may load before it starts
sub on_namespace_start {
    my ( $self, $relative_file ) = @_;

    my $file = $relative_file->file;

    return if !$self->{is_isolated_file}{$file};

    if ( my @loaded = sort grep { index( $_, "$file/" ) == 0 } keys %INC ) {
        my $isolated_pkg = $relative_file->pkg;
        my $loaded_pkgs  = join "\n    ", map { perl_file_to_pkg($_) } @loaded;

        die "--isolated-namespace $isolated_pkg was incorrectly loaded by other code.\n"
            . "Only code in $isolated_pkg may use it.  Loaded:\n"
            . "    $loaded_pkgs\n";
    }

    return;
}

1;

__END__
