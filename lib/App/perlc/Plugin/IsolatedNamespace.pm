package App::perlc::Plugin::IsolatedNamespace;

use strict;
use warnings;

use MooseX::Singleton;

use App::perlc::RelativeFile;

with 'App::perlc::Plugin';

use namespace::autoclean;

# Each config a namespace in lib dir the rest mustn't use, such as a QA dir only
# for QA scripts, or one microservice's code.  Checked after others in its dir;
# anything in it already loaded by other code is an error.

# Dir of each isolated App::perlc::RelativeFile, as a set
has 'is_isolated_file' => (
    is      => 'ro',
    isa     => 'HashRef',
    default => sub { {} },
);

# Validated as each added (a RelativeFile must exist).  Always a namespace:
# Foo::QA is Foo::QA::, Foo/QA is Foo/QA/; a .pm file is an error
around 'add_config' => sub {
    my ( $orig, $self, $isolated ) = @_;

    my $relative_file = App::perlc::RelativeFile->new(
        option       => '--isolated-namespace',
        value        => $isolated,
        is_namespace => 1,
    );

    $self->is_isolated_file->{ $relative_file->file } = 1;

    return $self->$orig($isolated);
};

# Ahead of other orderings, as isolation is a requirement
sub sort_priority {
    return 100;
}

# Isolated sort after others in same dir
sub on_sort {
    my ( $self, $relative_file_a, $relative_file_b ) = @_;

    my $is_isolated = $self->is_isolated_file;

    return ( $is_isolated->{ $relative_file_a->file } ? 1 : 0 ) <=> ( $is_isolated->{ $relative_file_b->file } ? 1 : 0 );
}

# Nothing in an isolated namespace may load before it starts
sub on_namespace_start {
    my ( $self, $relative_file ) = @_;

    my $file = $relative_file->file;

    return if !$self->is_isolated_file->{$file};

    if ( my @loaded = sort grep { index( $_, "$file/" ) == 0 } keys %INC ) {
        die "--isolated-namespace @{[ $relative_file->pkg ]} was already loaded by other code: @{[ join ', ', @loaded ]}\n";
    }

    return;
}

1;

__END__
