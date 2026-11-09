#!/usr/bin/env perl

use strict;
use warnings;

use Config;
use FindBin qw($Bin);

use Test2::V0;
use Test2::Util::Table qw(table);

plan 1;

# Reports the environment the tests run in, so that a failure from a machine
# that cannot be reached, such as a CPAN Testers smoker, says what it ran on.
# It runs first, and does not fail.

my %makefile_args = makefile_args("$Bin/../Makefile.PL");

diag "\nDIAGNOSTICS INFO IN CASE OF FAILURE:\n";

my @environment = ( [ 'perl', $] ], [ 'OS', $Config{osname} ], [ 'git', git_version() ] );
diag report_table( [qw(ENVIRONMENT VERSION)], \@environment );

for my $phase ( [ CONFIGURE => 'CONFIGURE_REQUIRES' ], [ RUNTIME => 'PREREQ_PM' ], [ TEST => 'TEST_REQUIRES' ] ) {
    my ( $name, $key ) = @{$phase};
    my $prereqs = $makefile_args{$key} || {};

    my @rows = map { [ $_, $prereqs->{$_} || 'any', module_version($_) ] }
        sort { lc $a cmp lc $b } keys %{$prereqs};

    # Every phase has prerequisites, so none found means the parser has lost
    # track of Makefile.PL
    if ( !@rows ) {
        diag "No $key found in Makefile.PL";
        next;
    }

    diag report_table( [ "$name PREREQUISITE", 'WANTS', 'HAS' ], \@rows );
}

pass 'reported the environment';

# The prerequisite hashes of the WriteMakefile call in Makefile.PL, read from
# its text.  Each is a literal hash of quoted module names to versions, one to
# a line, as in KEY => { 'Module::Name' => '1.23', ... }
sub makefile_args {
    my ($makefile_pl) = @_;

    open my $fh, '<', $makefile_pl or do {
        diag "Cannot read the prerequisites from $makefile_pl: $!";
        return;
    };
    my $source = do { local $/ = undef; <$fh> };
    close $fh or return;

    my %args;
    while ( $source =~ / \b ([A-Z_]+) \s* => \s* \{ ([^{}]*) \} /xg ) {
        my ( $key, $body ) = ( $1, $2 );

        $args{$key} = { $body =~ / '([\w:]+)' \s* => \s* '? ([\d._]+) '? /xg };
    }

    return %args;
}

sub git_version {
    open my $fh, '-|', 'git', '--version' or return 'N/A';
    my $output = <$fh> // '';
    close $fh or return 'N/A';

    return $output =~ /(\d+(?:\.\d+)+)/ ? $1 : 'N/A';
}

sub module_version {
    my ($module) = @_;

    ( my $file = "$module.pm" ) =~ s{::}{/}g;

    return eval { require $file; $module->VERSION } // 'N/A';
}

# A smoker may have no terminal to measure, and nothing here is wider than 80
sub report_table {
    my ( $header, $rows ) = @_;

    return join "\n", table( max_width => 80, header => $header, rows => $rows );
}
