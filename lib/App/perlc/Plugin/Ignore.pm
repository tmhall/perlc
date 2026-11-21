package App::perlc::Plugin::Ignore;

use strict;
use warnings;

use App::perlc::RelativeFile;

use parent 'App::perlc::Plugin';

# Each config a file, dir, package or namespace in lib dir to leave out of test
# script.  Ignoring a dir or namespace ignores everything beneath it.

sub new {
    my $class = shift;

    my $plugin = $class->SUPER::new;

    # File of each ignored App::perlc::RelativeFile, as a set
    $plugin->{is_ignored_file} = {};

    return $plugin;
}

# Validated as each added (a RelativeFile must exist), so a bad option fails
# before test script built
sub add_config {
    my ( $self, $ignore ) = @_;

    my $relative_file = App::perlc::RelativeFile->new(
        option => '--ignore',
        value  => $ignore,
    );

    $self->{is_ignored_file}{ $relative_file->file } = 1;

    return $self->SUPER::add_config($ignore);
}

sub on_filter {
    my ( $self, @relative_files ) = @_;

    return grep { !$self->{is_ignored_file}{ $_->file } } @relative_files;
}

1;

__END__
