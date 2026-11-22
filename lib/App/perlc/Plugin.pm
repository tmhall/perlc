package App::perlc::Plugin;

use strict;
use warnings;

# Plugin: a subclass of this class, added with --plugin Module=Optional String
# Configuration.  Each --plugin for one Module calls add_config on the same
# instance, so repeats accumulate configuration.  State is plain data in the
# instance's hash.
#
# A plugin with a runtime hook is written into the test script as stored, with
# Data::Dump, so it runs without App::perlc.  Store configs, not what they make,
# as a command's output: work that out in on_setup.
#
# Hooks a plugin may implement, called in order plugins added, but on_sort by
# sort_priority:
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
# $relative_file: an App::perlc::RelativeFile for the namespace or used package.
#
# on_filter: given one dir's packages and subdirs while test script built; each
# plugin gets what the last kept.  Filtering out a namespace skips all beneath.
#
# on_sort: -1, 0 or 1 like cmp; 0 leaves it to next plugin, natural sort of
# paths last.  Plugins asked by sort_priority(), a static integer, default 0,
# higher first.  Same priority: built-in plugins by option name, then each
# --plugin in order given.  Packages always before namespaces of same dir, so
# on_sort orders packages among packages, namespaces among namespaces.

# Singleton of each plugin class
my %instance_for_class;

sub instance {
    my $class = shift;

    my $instance = $instance_for_class{$class} ||= $class->new;

    return $instance;
}

# Make $plugin the instance, as the test script does with those the build stored
sub set_instance {
    my ( $class, $plugin ) = @_;

    $instance_for_class{$class} = $plugin;

    return;
}

# Next instance call builds a fresh one
sub clear_instance {
    my $class = shift;

    delete $instance_for_class{$class};

    return;
}

sub new {
    my $class = shift;

    my $plugin = bless { config => [] }, $class;

    return $plugin;
}

sub config {
    my $self = shift;

    return $self->{config};
}

sub add_config {
    my ( $self, $value ) = @_;

    push @{ $self->{config} }, $value;

    return;
}

# Default for on_sort implementers; see above
sub sort_priority {
    return 0;
}

1;

__END__
