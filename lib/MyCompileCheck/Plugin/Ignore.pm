package MyCompileCheck::Plugin::Ignore;

use strict;
use warnings;

use MooseX::Singleton;
use Pod::Usage qw(pod2usage);

# Circular, as MyCompileCheck also uses this package, but only needed at runtime
use MyCompileCheck ();
use MyCompileCheck::RelativeFile;

with 'MyCompileCheck::Plugin';

use namespace::autoclean;

# Each config is a file, directory, package, or namespace within the
# repository to leave out of the test script.  Ignoring a directory or
# namespace also ignores everything beneath it.

# The file of each ignored MyCompileCheck::RelativeFile, as a set
has 'is_ignored_file' => (
    is      => 'ro',
    isa     => 'HashRef',
    default => sub { {} },
);

# Validate as each is added, so a bad option fails before the test script is built
around 'add_config' => sub {
    my ( $orig, $self, $ignore ) = @_;

    my $relative_file = MyCompileCheck::RelativeFile->new(
        option => '--ignore',
        value  => $ignore,
    );

    if ( !$relative_file->exists ) {
        pod2usage(
            -msg     => "--ignore $ignore does not match anything in @{[ MyCompileCheck->instance->repository_path ]}",
            -verbose => 0,
        );
    }

    $self->is_ignored_file->{ $relative_file->file } = 1;

    return $self->$orig($ignore);
};

sub on_filter {
    my ( $self, @relative_files ) = @_;

    return grep { !$self->is_ignored_file->{ $_->file } } @relative_files;
}

1;

__END__
