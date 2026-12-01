package App::perlc::PluginBuild;

use strict;
use warnings;

use Carp qw(confess);

use App::perlc::LibPath;

# What build plugins see of the build, as $self->build: only what
# App::perlc::Plugin documents, not App::perlc itself

# relative_files: those on_build_filter kept; none while it runs
sub new {
    my ( $class, %args ) = @_;

    my $relative_files = delete $args{relative_files};

    confess "Unrecognized parameters: @{[ keys %args ]}" if keys %args;

    my $plugin_build = bless { relative_files => $relative_files }, $class;

    return $plugin_build;
}

sub lib_path {
    return App::perlc::LibPath->lib_path;
}

sub relative_files {
    my $self = shift;

    my $relative_files = $self->{relative_files} // confess 'relative_files is read before on_build_filter is done';

    return @$relative_files;
}

1;
