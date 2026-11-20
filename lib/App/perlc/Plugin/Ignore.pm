package App::perlc::Plugin::Ignore;

use strict;
use warnings;

use MooseX::Singleton;

use App::perlc::RelativeFile;

with 'App::perlc::Plugin';

use namespace::autoclean;

# Each config a file, dir, package or namespace in lib dir to leave out of test
# script.  Ignoring a dir or namespace ignores everything beneath it.

# File of each ignored App::perlc::RelativeFile, as a set
has 'is_ignored_file' => (
    is      => 'ro',
    isa     => 'HashRef',
    default => sub { {} },
);

# Validated as each added (a RelativeFile must exist), so a bad option fails
# before test script built
around 'add_config' => sub {
    my ( $orig, $self, $ignore ) = @_;

    my $relative_file = App::perlc::RelativeFile->new(
        option => '--ignore',
        value  => $ignore,
    );

    $self->is_ignored_file->{ $relative_file->file } = 1;

    return $self->$orig($ignore);
};

sub on_filter {
    my ( $self, @relative_files ) = @_;

    return grep { !$self->is_ignored_file->{ $_->file } } @relative_files;
}

1;

__END__
