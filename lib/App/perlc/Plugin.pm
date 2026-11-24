package App::perlc::Plugin;

use strict;
use warnings;

use App::perlc::Runtime;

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
#   on_filter( $relative_file )            True to use the package
#   on_sort( $relative_file_a, $relative_file_b )
#                                          Compare two packages, to order them
#   on_namespace_start( $namespace )       Before the first package in the
#                                          namespace, or beneath it, is used
#   on_preprocess_use( $file_being_checked )
#                                          Before the package is used
#   on_require( $file_being_checked, $required_file )
#                                          Before a .pm file of the lib dir
#                                          is required; die to reject it
#   on_postprocess_use( $file_being_checked )
#                                          After the package is used
#
# Each an App::perlc::RelativeFile:
#   $relative_file       a package found in the lib dir
#   $namespace           a namespace with a package used
#   $file_being_checked  the package the test script is using
#   $required_file       the .pm file being required
#
# on_filter: once per package while test script built, used only if every plugin
# returns true.
#
# on_sort: -1, 0 or 1 like cmp, for any two packages kept; 0 leaves it to next
# plugin, natural sort of dir then basename last.  Plugins asked by
# sort_priority(), a static integer, default 0, higher first.  Same priority:
# built-in plugins by option name, then each --plugin in order given.
#
# on_namespace_start: once per namespace with a package used.  Not all its
# packages need come next: on_sort may mix those of different namespaces.
#
# on_require: experimental.  Each require of the lib dir's .pm files, by any
# code, even one already loaded.  $file_being_checked undef outside the test
# script's uses, such as during on_setup.  Only plugins listing it in
# runtime_hooks make perlc override CORE::GLOBAL::require.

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

# Runtime hooks this plugin uses: by default, those its class implements.
# Override when one depends on the configuration.
sub runtime_hooks {
    my $self = shift;

    my @runtime_hooks = grep { $self->can($_) } App::perlc::Runtime::RUNTIME_HOOKS();

    return @runtime_hooks;
}

1;

__END__
