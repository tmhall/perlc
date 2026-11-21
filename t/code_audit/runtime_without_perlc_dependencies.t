#!/usr/bin/env perl

use strict;
use warnings;

use Test2::V0;

use Capture::Tiny qw(capture);
use Carp qw(confess);
use FindBin qw($Bin);

use lib "$Bin/../lib";
use Local::CodeAudit qw(manifest_files);

# Checked process loads App::perlc::Runtime and plugins with a runtime hook,
# never perlc's own dependencies, so a repository is checked as it runs in
# production.  Each loaded in a fresh perl, from the MANIFEST's plugins.
#
# allowed_plugins: plugins whose own dependencies load the module anyway
my @cases = (
    {   module          => 'Moose',
        allowed_plugins => [],
    },
    {   module          => 'Path::Tiny',
        allowed_plugins => [],
    },
    {   module          => 'List::Util',
        allowed_plugins => [               # JSON::PP loads List::Util
            'App::perlc::Plugin::EnvOverrideCmd',
            'App::perlc::Plugin::EnvOverrideJson',
        ],
    },
    {   module          => 'Pod::Usage',
        allowed_plugins => [],
    },
    {   module          => 'Data::Dump',
        allowed_plugins => [],
    },
);

plan 1 + @cases;

my $lib_dir = "$Bin/../../lib";

my @plugins = map { s{\Alib/}{}xr =~ s{\.pm\z}{}xr =~ s{/}{::}gxr } manifest_files(qr{\Alib/App/perlc/Plugin/.+\.pm\z}x);

my $runtime_load    = load_after_runtime();
my @runtime_plugins = grep { $_->{has_runtime_hook} } map { load_after_runtime($_) } @plugins;

ok( scalar @runtime_plugins, 'some plugins have a runtime hook' );

for my $case (@cases) {
    my $module          = delete $case->{module}          // confess 'module is required';
    my $allowed_plugins = delete $case->{allowed_plugins} // confess 'allowed_plugins is required';

    confess "Unrecognized keys: @{[ keys %$case ]}" if keys %$case;

    subtest "$module not loaded" => sub {
        plan 2;

        my $module_file = $module =~ s{::}{/}gr . '.pm';

        my %is_allowed_plugin = map { $_ => 1 } @$allowed_plugins;

        my @loading_plugins = map { $_->{plugin} }
            grep { $_->{loaded_files}{$module_file} && !$is_allowed_plugin{ $_->{plugin} } } @runtime_plugins;

        ok( !$runtime_load->{loaded_files}{$module_file}, "App::perlc::Runtime loads without $module" );
        is( \@loading_plugins, [], "no plugin with a runtime hook loads $module, but those allowed" )
            or note 'Runtime plugins: ', join ' ', map { $_->{plugin} } @runtime_plugins;
    };
}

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

    my $load = {
        plugin           => $plugin,
        has_runtime_hook => $has_runtime_hook,
        loaded_files     => { map { $_ => 1 } @loaded_files },
    };

    return $load;
}
