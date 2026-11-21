#!/usr/bin/env perl

use strict;
use warnings;

use Test2::V0;

plan 3;

use Capture::Tiny qw(capture);
use FindBin qw($Bin);

use lib "$Bin/../lib";
use Local::CodeAudit qw(manifest_files);

# The checked process loads App::perlc::Runtime and the plugins with a runtime
# hook, never perlc's Moose, so a repository is checked as it runs in production.
# Each loaded in a fresh perl, from the MANIFEST's plugins.

my $lib_dir = "$Bin/../../lib";

my @plugins = map { s{\Alib/}{}xr =~ s{\.pm\z}{}xr =~ s{/}{::}gxr } manifest_files(qr{\Alib/App/perlc/Plugin/.+\.pm\z}x);

# Loads of each plugin: does it have a runtime hook, and is Moose then loaded
my @plugin_loads = map { load_after_runtime($_) } @plugins;

my @runtime_plugins = map { $_->{plugin} } grep { $_->{has_runtime_hook} } @plugin_loads;
my @moose_plugins   = map { $_->{plugin} } grep { $_->{has_runtime_hook} && $_->{loads_moose} } @plugin_loads;

ok( !load_after_runtime()->{loads_moose}, 'App::perlc::Runtime loads without Moose' );
ok( scalar @runtime_plugins,              'some plugins have a runtime hook' );
is( \@moose_plugins, [], 'no plugin with a runtime hook loads Moose' ) or note "Runtime plugins: @runtime_plugins";

# Load App::perlc::Runtime, then $plugin if given, in a fresh perl
sub load_after_runtime {
    my ($plugin) = @_;

    my $report_code = <<'END_OF_CODE';
my $plugin = shift;
if ( defined $plugin ) {
    eval "require $plugin; 1" or die $@;
}
my $has_runtime_hook = defined $plugin && grep { $plugin->can($_) } App::perlc::Runtime::RUNTIME_HOOKS();
print $has_runtime_hook ? 1 : 0, ' ', $INC{'Moose.pm'} ? 1 : 0, "\n";
END_OF_CODE

    my ( $stdout, $stderr, $exit ) = capture {
        system $^X, "-I$lib_dir", '-MApp::perlc::Runtime', '-e', $report_code, defined $plugin ? $plugin : ();
    };

    die "Unable to load @{[ $plugin // 'App::perlc::Runtime' ]}: $stderr" if $exit;

    my ( $has_runtime_hook, $loads_moose ) = split ' ', $stdout;

    my $load = {
        plugin           => $plugin,
        has_runtime_hook => $has_runtime_hook,
        loads_moose      => $loads_moose,
    };

    return $load;
}
