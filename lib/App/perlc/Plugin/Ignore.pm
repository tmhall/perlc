package App::perlc::Plugin::Ignore;

use strict;
use warnings;

use List::Util qw(any);

use App::perlc::RelativeFile;

use parent 'App::perlc::Plugin';

# Each config a file, dir, package or namespace in lib dir to leave out of test
# script.  Ignoring a dir or namespace ignores everything beneath it.

# Validated as each added (a RelativeFile must exist), so a bad option fails
# before lib dir scanned
sub build_add_config {
    my ( $self, $ignore ) = @_;

    App::perlc::RelativeFile->new(
        option => '--ignore',
        value  => $ignore,
    );

    return $self->SUPER::build_add_config($ignore);
}

# App::perlc::RelativeFile of each config
sub on_build_setup {
    my $self = shift;

    my @ignored = map { App::perlc::RelativeFile->new( option => '--ignore', value => $_ ) } @{ $self->config };

    $self->{ignored} = \@ignored;

    return;
}

sub on_build_filter {
    my ( $self, $relative_file ) = @_;

    my $is_ignored = any { $_->subsumes($relative_file) } @{ $self->{ignored} };

    return !$is_ignored;
}

1;

__END__
