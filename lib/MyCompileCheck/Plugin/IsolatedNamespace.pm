package MyCompileCheck::Plugin::IsolatedNamespace;

use strict;
use warnings;

use MooseX::Singleton;

use MyCompileCheck::RelativeFile;

with 'MyCompileCheck::Plugin';

use namespace::autoclean;

# Each config is a namespace within the repository that should not be used by
# the rest of it, such as a QA directory only for QA scripts, or code specific
# to one microservice.  It is compile checked after the others in its
# directory, and anything within it that was already loaded by other code is
# an error.

# The directory of each isolated MyCompileCheck::RelativeFile, as a set
has 'is_isolated_file' => (
    is      => 'ro',
    isa     => 'HashRef',
    default => sub { {} },
);

# Validated as each is added, as a RelativeFile must exist.  Always a
# namespace, so Foo::QA is Foo::QA:: and Foo/QA is Foo/QA/, while a .pm file
# is an error.
around 'add_config' => sub {
    my ( $orig, $self, $isolated ) = @_;

    my $relative_file = MyCompileCheck::RelativeFile->new(
        option       => '--isolated-namespace',
        value        => $isolated,
        is_namespace => 1,
    );

    $self->is_isolated_file->{ $relative_file->file } = 1;

    return $self->$orig($isolated);
};

# Ahead of any ordering of the others, as isolation is a requirement
sub sort_priority {
    return 100;
}

# The isolated sort after the others of the same directory
sub on_sort {
    my ( $self, $relative_file_a, $relative_file_b ) = @_;

    my $is_isolated = $self->is_isolated_file;

    return ( $is_isolated->{ $relative_file_a->file } ? 1 : 0 ) <=> ( $is_isolated->{ $relative_file_b->file } ? 1 : 0 );
}

# Nothing within an isolated namespace may be loaded before it starts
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
