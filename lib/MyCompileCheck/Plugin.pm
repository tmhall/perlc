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
# plugins were added:
#
#   on_setup()                             The test script has started
#   on_namespace_start( $relative_file )   Before the packages of a namespace
#   on_preprocess_use( $relative_file )    Before the package is used
#   on_postprocess_use( $relative_file )   After the package is used
#
# $relative_file is a MyCompileCheck::RelativeFile for the namespace or the
# used package.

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
