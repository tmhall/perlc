#!/usr/bin/env perl

use strict;
use warnings;

use Test2::V0;

plan 4;

use Capture::Tiny qw(capture);
use FindBin qw($Bin);

use lib "$Bin/../../lib";
use App::perlc::Path qw(path);

# Checked process loads App::perlc::Runtime and plugins with a runtime hook,
# nothing else, so a repository is checked as it runs in production.  Each
# loaded in a fresh perl, from the MANIFEST's plugins.  perlc's own modules
# (App::perlc::...) always allowed, except App::perlc::OO, for the build side only.

# Loaded today on some supported perl (core modules' own needs vary by
# version and platform); sub-issues of #285 remove them.  * matches one
# name part, such as File::Spec's module for the platform.  CI runs this on the
# latest perl only, so an entry it doesn't load there may be for an older one.
my @allowed_modules = qw(
    Config
    Cwd
    Exporter
    File::Basename
    File::Spec
    File::Spec::*
    XSLoader
    constant
    lib
    overloading
    parent
    strict
    vars
    warnings
    warnings::register
);

# Plugin => modules its own needs load
my %allowed_modules_for_plugin = ();

my $lib_dir = "$Bin/../../lib";

my @manifest = map { m{\A(\S+)}x ? $1 : () } path("$Bin/../../MANIFEST")->lines_utf8( { chomp => 1 } );

my @plugins = grep {m{\Alib/App/perlc/Plugin/.+\.pm\z}x} @manifest;

# File names to package names
for my $plugin (@plugins) {
    $plugin =~ s{\Alib/}{}x;
    $plugin =~ s{\.pm\z}{}x;
    $plugin =~ s{/}{::}gx;
}

my $runtime_load    = load_after_runtime();
my @runtime_plugins = grep { $_->{has_runtime_hook} } map { load_after_runtime($_) } @plugins;

ok( scalar @runtime_plugins, 'some plugins have a runtime hook' );

my $allowed_module_pattern = module_name_pattern(@allowed_modules);

my @unexpected_runtime_modules = grep { $_ !~ $allowed_module_pattern } @{ $runtime_load->{loaded_modules} };

is( \@unexpected_runtime_modules, [], 'App::perlc::Runtime loads only allowed modules' );

subtest 'plugins with a runtime hook load only allowed modules' => sub {
    plan scalar @runtime_plugins;

    for my $runtime_plugin (@runtime_plugins) {
        my $plugin = $runtime_plugin->{plugin};

        my $allowed_for_plugin_pattern = module_name_pattern( @{ $allowed_modules_for_plugin{$plugin} // [] } );

        my @unexpected_modules
            = grep { $_ !~ $allowed_module_pattern && $_ !~ $allowed_for_plugin_pattern } @{ $runtime_plugin->{loaded_modules} };

        is( \@unexpected_modules, [], "$plugin loads only allowed modules" );
    }
};

# Stale allowance would cover a plugin added later under that name
my %is_runtime_plugin = map { $_->{plugin} => 1 } @runtime_plugins;

my @stale_plugin_allowances = grep { !$is_runtime_plugin{$_} } sort keys %allowed_modules_for_plugin;

is( \@stale_plugin_allowances, [], 'every plugin allowance names a plugin with a runtime hook' );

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

    # Others' modules and App::perlc::OO only, by name
    my @loaded_modules = grep { !m{\AApp/perlc/(?!OO[/.])}x } @loaded_files;

    for my $loaded_module (@loaded_modules) {
        $loaded_module =~ s{\.pm\z}{}x;
        $loaded_module =~ s{/}{::}gx;
    }

    @loaded_modules = sort @loaded_modules;

    my $load = {
        plugin           => $plugin,
        has_runtime_hook => $has_runtime_hook,
        loaded_modules   => \@loaded_modules,
    };

    return $load;
}

# Matches any of @module_names, with * as one name part
sub module_name_pattern {
    my @module_names = @_;

    my @name_patterns = map {quotemeta} @module_names;

    for (@name_patterns) {
        s{\\\*}{\\w+}gx;
    }

    my $alternatives = join '|', @name_patterns;

    my $module_name_pattern = qr{\A(?:$alternatives)\z}x;

    return $module_name_pattern;
}
