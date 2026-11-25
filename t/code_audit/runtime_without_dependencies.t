#!/usr/bin/env perl

use strict;
use warnings;

use Test2::V0;

use Capture::Tiny qw(capture);
use FindBin qw($Bin);

use lib "$Bin/../lib";
use Local::CodeAudit qw(manifest_files);

# Checked process loads App::perlc::Runtime and plugins with a runtime hook,
# nothing else, so a repository is checked as it runs in production.  Each
# loaded in a fresh perl, from the MANIFEST's plugins.  perlc's own modules
# (App::perlc::...) always allowed.

# Loaded today; sub-issues of #285 remove them
my @allowed_modules = qw(
    Carp
    Config
    Cwd
    Exporter
    File::Basename
    File::Spec
    File::Spec::Unix
    XSLoader
    constant
    lib
    overloading
    parent
    strict
    warnings
    warnings::register
);

# Plugin => modules its own needs load
my %allowed_modules_for_plugin = ();

my $lib_dir = "$Bin/../../lib";

my @plugins = map { s{\Alib/}{}xr =~ s{\.pm\z}{}xr =~ s{/}{::}gxr } manifest_files(qr{\Alib/App/perlc/Plugin/.+\.pm\z}x);

my $runtime_load    = load_after_runtime();
my @runtime_plugins = grep { $_->{has_runtime_hook} } map { load_after_runtime($_) } @plugins;

plan 4 + @runtime_plugins;

ok( scalar @runtime_plugins, 'some plugins have a runtime hook' );

my %is_allowed_module = map { $_ => 1 } @allowed_modules;

my @unexpected_runtime_modules = grep { !$is_allowed_module{$_} } @{ $runtime_load->{loaded_modules} };

is( \@unexpected_runtime_modules, [], 'App::perlc::Runtime loads only allowed modules' );

for my $runtime_plugin (@runtime_plugins) {
    my $plugin = $runtime_plugin->{plugin};

    my %is_allowed_for_plugin = map { $_ => 1 } @{ $allowed_modules_for_plugin{$plugin} // [] };

    my @unexpected_modules
        = grep { !$is_allowed_module{$_} && !$is_allowed_for_plugin{$_} } @{ $runtime_plugin->{loaded_modules} };

    is( \@unexpected_modules, [], "$plugin loads only allowed modules" );
}

# Stale allowances would cover a module loaded again later
my %is_loaded_module = map { $_ => 1 } map { @{ $_->{loaded_modules} } } $runtime_load, @runtime_plugins;

my @stale_allowed_modules = grep { !$is_loaded_module{$_} } @allowed_modules;

is( \@stale_allowed_modules, [], 'every allowed module is loaded' );

my %runtime_plugin_named = map { $_->{plugin} => $_ } @runtime_plugins;

my @stale_plugin_allowances;

for my $plugin ( sort keys %allowed_modules_for_plugin ) {
    my $runtime_plugin = $runtime_plugin_named{$plugin};

    if ( !$runtime_plugin ) {
        push @stale_plugin_allowances, "$plugin: not a plugin with a runtime hook";
        next;
    }

    my %is_loaded_by_plugin = map { $_ => 1 } @{ $runtime_plugin->{loaded_modules} };

    push @stale_plugin_allowances,
        map {"$plugin: $_ not loaded"} grep { !$is_loaded_by_plugin{$_} } @{ $allowed_modules_for_plugin{$plugin} };
}

is( \@stale_plugin_allowances, [], 'every plugin allowance names a runtime plugin and modules it loads' );

# Load App::perlc::Runtime, then $plugin if given, in a fresh perl
sub load_after_runtime {
    my ($plugin) = @_;

    my $report_code = <<'END_OF_CODE';
my $plugin = shift;
if ( defined $plugin ) {
    eval "require $plugin; 1" or die $@;
}
my $has_runtime_hook = defined $plugin && grep { $plugin->can($_) } App::perlc::Runtime::RUNTIME_HOOKS();
print join( ' ', $has_runtime_hook ? 1 : 0, keys %INC ), "\n";
END_OF_CODE

    my ( $stdout, $stderr, $exit ) = capture {
        system $^X, "-I$lib_dir", '-MApp::perlc::Runtime', '-e', $report_code, defined $plugin ? $plugin : ();
    };

    die "Unable to load @{[ $plugin // 'App::perlc::Runtime' ]}: $stderr" if $exit;

    my ( $has_runtime_hook, @loaded_files ) = split ' ', $stdout;

    # Others' modules only, by name
    my @loaded_modules = sort map { s{\.pm\z}{}xr =~ s{/}{::}gxr } grep { !m{\AApp/perlc/}x } @loaded_files;

    my $load = {
        plugin           => $plugin,
        has_runtime_hook => $has_runtime_hook,
        loaded_modules   => \@loaded_modules,
    };

    return $load;
}
