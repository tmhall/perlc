package App::perlc::Plugin;

use strict;
use warnings;

use App::perlc::Runtime;
use App::perlc::Util qw(lazy_confess);

# ------------------------------------------------------------------------------
# Class methods

# Singleton of each plugin class
{
    my %instance_for_class;

    sub instance {
        my $class = shift;

        my $instance = $instance_for_class{$class} ||= $class->new;

        return $instance;
    }

    # Make $plugin the instance, as the generated script does with those the
    # build stored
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
}

# Plugins' view of the build, outside any plugin's hash, so never written
# into the generated script.  Set by App::perlc only while build hooks run.
{
    my $plugin_build;

    sub build {
        return $plugin_build // lazy_confess('build is only for build hooks, while perlc builds the generated script');
    }

    sub set_build {
        my ( $class, $given_plugin_build ) = @_;

        $plugin_build = $given_plugin_build;

        return;
    }
}

# Plugins' view of the generated script's run, outside any plugin's hash, so
# never written into the script.  Set by App::perlc::Runtime there, so unset
# at build.
{
    my $plugin_runtime;

    sub runtime {
        return $plugin_runtime // lazy_confess('runtime is only for runtime hooks, in the generated script');
    }

    sub set_runtime {
        my ( $class, $given_plugin_runtime ) = @_;

        $plugin_runtime = $given_plugin_runtime;

        return;
    }
}

# ------------------------------------------------------------------------------
# Constructor

sub new {
    my $class = shift;

    my $plugin = bless { config => [] }, $class;

    return $plugin;
}

# ------------------------------------------------------------------------------
# Instance methods

sub config {
    my $self = shift;

    return $self->{config};
}

sub build_add_config {
    my ( $self, $value ) = @_;

    push @{ $self->{config} }, $value;

    return;
}

# Default for on_build_sort implementers
sub build_sort_priority {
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

=head1 NAME

App::perlc::Plugin - Base class for perlc plugins

=head1 SYNOPSIS

    package My::Plugin::SetEnv;

    use strict;
    use warnings;

    use parent 'App::perlc::Plugin';

    # Each config NAME=value, set in %ENV before any package is used
    sub build_add_config {
        my ( $self, $assignment ) = @_;

        if ( $assignment !~ /\A\w+=/ ) {
            die "My::Plugin::SetEnv: '$assignment' is not NAME=value\n";
        }

        return $self->SUPER::build_add_config($assignment);
    }

    sub on_runtime_setup {
        my $self = shift;

        for my $assignment ( @{ $self->config } ) {
            my ( $name, $value ) = split /=/, $assignment, 2;

            $ENV{$name} = $value;
        }

        return;
    }

    1;

Then, with My/Plugin/SetEnv.pm in the lib directory or in @INC:

    perlc --plugin My::Plugin::SetEnv=TZ=UTC --plugin My::Plugin::SetEnv=LANG=C

=head1 DESCRIPTION

A perlc plugin is a subclass of App::perlc::Plugin, added with --plugin.  It takes part in the compile check by implementing any of the L</HOOKS>.  Many of perlc's own options, such as --ignore and --isolated-namespace, are plugins too.

The lib directory being checked is in @INC when plugins are loaded, so a plugin can live in the repository it checks.

=head1 CONFIGURATION

A plugin is given as C<--plugin Module=configuration>.  Everything after the first "=" is one string, passed to build_add_config, described under L</METHODS>.  With no "=", the plugin is added with no configuration, and build_add_config is not called.

perlc makes one instance of each plugin class.  Giving --plugin again for the same module calls build_add_config on the same instance, so its configuration accumulates, in the order given.

One string for each --plugin is all the configuration a plugin gets.  A plugin needing structure parses the string itself, as --env-override-json does with JSON, or takes one value per --plugin, as --ignore does.  Some of perlc's own plugins also have flag options of their own, such as --fake-missing-cpan-quiet; a plugin added with --plugin cannot.

A user can still give a plugin an option of its own, saved with perlc config add as a custom option.  One that takes a value fills it in for its token; a fixed configuration string can stand for a setting.  These recreate --isolated-namespace and --isolated-namespace-require for a plugin Foo::Bar whose build_add_config takes (require) as the setting:

    perlc config add foobar=NAMESPACE --description 'Compile NAMESPACE last' --plugin 'Foo::Bar=NAMESPACE'
    perlc config add foobar-require --description 'Also fail on requires of isolated namespaces' --plugin 'Foo::Bar=(require)'
    perlc --foobar My::Legacy --foobar-require

See L<perlc/SAVED CONFIGURATION>.

=head1 HOOKS

Each hook is a method a plugin may implement.  Plugins are called in the order they were added: perlc's own plugins by option name, then each --plugin in the order given.  on_build_sort is the exception; see below.

The hooks are given App::perlc::RelativeFile objects, each for a package or a namespace in the lib directory.

=head2 Build hooks

These are called by perlc while it builds the generated script, so they decide what the script uses and in what order.

Each step that calls a hook for every package, filtering and sorting, has a setup hook of its own, called once just before it.  Prepare for a step in its setup hook, which sees the packages as that step will, even if perlc adds a step before it later.

=over 4

=item on_build_setup()

Called once, before any other build hook, for setup not tied to a step.  Every build_add_config has been called by then, so it sees the whole configuration.  L<App::perlc::Plugin::ProgressBar> finds the terminal's width here.

=item on_build_filter_setup()

Called once, just before filtering.

=item on_build_filter( $relative_file )

Called once for each package found in the lib directory.  Returns true if the package should be used.  A package is used only if every plugin returns true for it.

To filter by namespace, use subsumes: C<$namespace-E<gt>subsumes( $relative_file )> is true for everything beneath that namespace.

=item on_build_sort_setup()

Called once, just before sorting.  on_build_sort sees only two packages each time, so an order that depends on the whole list, such as a count, a rank or a shuffled position, is worked out here.  L<App::perlc::Plugin::SortMostUsed> is an example: it reads each package's source here to count its users.

=item on_build_sort( $relative_file_a, $relative_file_b )

Compares any two packages that are used, returning -1, 0 or 1 like cmp.

The on_build_sort hooks are called in order of L</build_sort_priority>, highest first, and the first non-zero result decides the order.  Two plugins with on_build_sort may not have the same priority, as which one decides would then be ambiguous: perlc dies before sorting.  When every plugin returns 0, the packages are in a natural sort of the directory and then the file name, which puts a directory's packages before those of its subdirectories.

=item on_build_finish()

Called once, after sorting, as the last build hook.  L</build> gives the packages in their final order.

=back

=head2 Runtime hooks

Using a runtime hook changes the compile check only by what the plugin does in it.  Most are called at points the script reaches anyway, to observe it.  on_runtime_setup gives the plugin control as the script starts, but one that does nothing changes nothing.

The exception is on_runtime_require: to call it, perlc overrides CORE::GLOBAL::require, which changes the compile check even when the hook does nothing.  To minimize this impact, perlc overrides it only when a plugin lists on_runtime_require in L</runtime_hooks>.

These are called by the generated script itself, in the process that compile checks the repository, in this order:

=over 4

=item on_runtime_setup()

Called once, as the script starts, before any package is used.  Set up state that only the generated script uses here, as L<App::perlc::Plugin::UseStrict> does.

=item on_runtime_namespace_start( $namespace )

Called once for each namespace with a package used, before the first package in it, or beneath it, is used.  Its packages do not all have to come next, as on_build_sort can mix packages of different namespaces.

=item on_runtime_preprocess_use( $file_being_checked )

Called before each package is used.

=item on_runtime_require( $file_being_checked, $required_file )

Using this hook changes the compile check itself, as described below.  Called whenever any code requires a ".pm" file in the lib directory, including through C<use parent>, and even when the file is already loaded.  It is called before the file is loaded, and dies to reject it.

$file_being_checked is the package that the script is using, whose loading led to the require, as given to on_runtime_preprocess_use and on_runtime_postprocess_use.  It is undef for a require outside those uses, such as one in an on_runtime_setup hook or a --setup-do file.  Requires of anything else, such as a CPAN module or a version, are not passed to it.

perlc implements this hook by overriding CORE::GLOBAL::require before any plugin is loaded, and only when a plugin uses it, so that otherwise the repository's code loads as usual.  While it is overridden, an error from a failed require names perlc's override as where the require happened, and a module calling caller at file level sees one more frame.  Before Perl 5.16, a require with no argument, which requires the file named in C<$_>, may crash perl while CORE::GLOBAL::require is overridden (perl #78260).  perlc fails if something else, such as a debugger or a profiler, has already overridden CORE::GLOBAL::require.

=item on_runtime_postprocess_use( $file_being_checked )

Called after each package is used.

=item on_runtime_finish()

Called once, after the last package is used.  It is not called when a package fails to compile, as perl stops there.

=back

=head2 Plugins in the generated script

A plugin using any runtime hook is written into the generated script as its build hooks left it, with Data::Dump, and runs there without perlc or perlc's own dependencies.  So:

=over 4

=item *

Its state must be plain data in the instance's hash: no objects holding code, file handles or the like.

=item *

Anything it loads, such as a module it uses, is loaded into the process that compile checks the repository, before the repository's modules, and can hide a use missing from the repository's code.

=item *

The script is written to the shared temporary directory, so a plugin whose configuration leads to something that should not be saved there, such as the output of a command, stores only the configuration and works out the rest in on_runtime_setup.

=back

A plugin with only build hooks never runs during the compile check, so it can use any module it likes.  L<App::perlc::Plugin::Ignore> uses List::Util.

A plugin with runtime hooks runs during the compile check, so it loads as little as it can.  Its build-time methods, those named build_ or on_build_, require their modules lazily, so none load when the generated script calls its runtime hooks.  L<App::perlc::Plugin::EnvOverrideJson> decodes its JSON in build_add_config, so JSON::PP never loads during the compile check.

App::perlc::Plugin is a plain blessed hash with no dependencies, so it loads nothing into the compile check.  Build a runtime plugin the same way, not with Moose or Moo.  perlc holds its own plugins to this in xt/author/runtime_without_dependencies.t.

=head1 METHODS

=over 4

=item build_add_config( $configuration )

Called with the string after "=" for each --plugin naming this class.  The default stores it, for L</config> to return.

Override it to parse and validate the configuration, so that a bad value fails before the generated script is built.  Die with a message that says what to fix, ending in a newline, and call C<$self-E<gt>SUPER::build_add_config( $configuration )> to store it.

=item config

Returns an array reference of each configuration added, in the order given.

=item build

In a build hook, returns the build.  It dies anywhere else, such as in build_add_config or the generated script.  The build has these methods:

=over 4

=item *

lib_path returns the lib directory's absolute path.

=item *

relative_files returns the packages as they stand when the hook is called: every package found in on_build_setup, on_build_filter_setup and on_build_filter, those on_build_filter kept in on_build_sort_setup and on_build_sort, and those in their final order in on_build_finish.

=back

=item runtime

In a runtime hook, returns the generated script's runtime.  It dies at build time.  The runtime has these methods:

=over 4

=item *

lib_path returns the lib directory's absolute path, as added to @INC, so it begins the %INC paths of the packages loaded from it.

=item *

package_count returns the number of packages the generated script uses.

=back

=item build_sort_priority

Returns a static integer: the order in which on_build_sort hooks are called, highest first.  It is 0 by default.  --isolated-namespace uses 100, so that isolated namespaces stay last, L<App::perlc::Plugin::SortMostUsed> uses 50, and L<App::perlc::Plugin::SortShuffle> uses -50, so that it only orders what every other sort plugin leaves equal.

No two plugins with on_build_sort may have the same priority, so perlc dies if they do, naming both.  Two plugins that keep the default of 0 hit this, as which one should decide is a choice to make: drop one, or give one a different priority.

=item runtime_hooks

Returns the names of the runtime hooks this plugin uses.  By default, that is every runtime hook its class implements.  A plugin that uses one only in some configurations, such as on_runtime_require, overrides it to return only those it uses, so that perlc does not override CORE::GLOBAL::require when it does not need to.  --isolated-namespace is an example: it implements on_runtime_require, but lists it only with --isolated-namespace-require.

=back

=head1 SEE ALSO

L<App::perlc::RelativeFile>, the type the hooks are given, and L<perlc>.

=head1 SUPPORT

Report bugs at L<https://github.com/tmhall/perlc/issues>.

=head1 SOURCE

L<https://github.com/tmhall/perlc>

=head1 AUTHOR

Miller Hall E<lt>tmhall@cpan.orgE<gt>

=head1 COPYRIGHT AND LICENSE

This software is copyright (c) 2026 by Miller Hall E<lt>tmhall@cpan.orgE<gt>.

This library is free software; you can redistribute it and/or modify it under
the same terms as Perl itself.

See L<https://dev.perl.org/licenses/>

=cut
