package App::perlc::Plugin::IsolatedNamespace;

use strict;
use warnings;

use App::perlc::RelativeFile;
use App::perlc::Util qw(perl_file_to_pkg);

use parent 'App::perlc::Plugin';

# Each config a namespace in lib dir the rest mustn't use, such as a QA dir only
# for QA scripts, or one microservice's code.  Checked after everything outside;
# anything in it already loaded by other code is an error.

sub new {
    my $class = shift;

    my $plugin = $class->SUPER::new;

    # App::perlc::RelativeFile of each config
    $plugin->{isolated} = [];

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

    push @{ $self->{isolated} }, $relative_file;

    return $self->SUPER::add_config($isolated);
}

# Ahead of other orderings, as isolation is a requirement
sub sort_priority {
    return 100;
}

# Isolated after everything outside.  A count, so one isolated inside another is
# after the rest of that one.
sub on_sort {
    my ( $self, $relative_file_a, $relative_file_b ) = @_;

    my $isolated_count_a = grep { $_->subsumes($relative_file_a) } @{ $self->{isolated} };
    my $isolated_count_b = grep { $_->subsumes($relative_file_b) } @{ $self->{isolated} };

    my $isolated_count_cmp = $isolated_count_a <=> $isolated_count_b;

    return $isolated_count_cmp;
}

# Nothing in an isolated namespace may load before it starts
sub on_namespace_start {
    my ( $self, $relative_file ) = @_;

    my ($isolated_namespace) = grep { $_->pkg eq $relative_file->pkg } @{ $self->{isolated} }
        or return;

    my $isolated_pkg = $isolated_namespace->pkg;
    my $file         = $isolated_namespace->file;

    if ( my @loaded = sort grep { index( $_, "$file/" ) == 0 } keys %INC ) {
        my $loaded_pkgs = join "\n    ", map { perl_file_to_pkg($_) } @loaded;

        die "--isolated-namespace $isolated_pkg was incorrectly loaded by other code.\n"
            . "Only code in $isolated_pkg may use it.  Loaded:\n"
            . "    $loaded_pkgs\n";
    }

    return;
}

1;

__END__
