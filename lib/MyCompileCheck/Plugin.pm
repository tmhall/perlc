package MyCompileCheck::Plugin;

use strict;
use warnings;

use Moose::Role;

use namespace::autoclean;

# A plugin is a MooseX::Singleton class that consumes this role, added with
# --plugin Module=Optional String Configuration.  Each --plugin for the same
# Module calls add_config on the same instance, so repeating it accumulates
# configuration.
#
# A plugin may implement any of these hooks, which are called in the order the
# plugins were added, except on_sort which is called by sort_priority:
#
#   on_setup()                             The test script has started
#   on_filter( @relative_files )           Return only the entries of a
#                                          directory that should be used
#   on_sort( $relative_file_a, $relative_file_b )
#                                          Compare two entries of the same
#                                          directory, to order the packages
#   on_namespace_start( $relative_file )   Before the packages of a namespace
#   on_preprocess_use( $relative_file )    Before the package is used
#   on_postprocess_use( $relative_file )   After the package is used
#
# $relative_file is a MyCompileCheck::RelativeFile for the namespace or the
# used package.
#
# on_filter is given the packages and subdirectories of one directory while
# the test script is built, and each plugin receives what the previous one
# kept.  Filtering out a namespace also skips everything beneath it.
#
# on_sort returns -1, 0, or 1 like cmp, or 0 to leave the decision to the next
# plugin.  A plugin implementing it must also implement sort_priority(),
# returning a static integer.  The on_sort of higher priorities are asked
# first, and the natural sort of the paths is the final fallback.

has 'config' => (
    is      => 'ro',
    isa     => 'ArrayRef',
    default => sub { [] },
);

sub add_config {
    my ( $self, $value ) = @_;

    push @{ $self->config }, $value;

    return;
}

1;

__END__
