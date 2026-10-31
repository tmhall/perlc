#!/usr/bin/env perl

$VERSION = '0.1';

use strict;
use warnings;

use FindBin qw($Bin);
use Getopt::Long qw(GetOptions);
use Pod::Usage qw(pod2usage);

use lib "$Bin/../lib";

use MyCompileCheck;

main();
exit;

sub main {
    my $perlc_builder = MyCompileCheck->new( argv => [@ARGV] );
    $perlc_builder->build_test_script();

    chdir $perlc_builder->test_script_path->parent;

    exec 'perl', '-wc', $perlc_builder->test_script_path->basename;
}

1;

__END__

=head1 NAME

perl_compile_check.pl - Run perl -c on a constructed startup file

=head1 SYNOPSIS

./perl_compile_check.pl

=head1 OPTIONS

=over 4

=item --repository, --lib, --dir <directory>

The lib directory to compile check.  This can be determined dynamically via a combination of the CWD and the INC directories if a configuration state is saved for the repository.

=item --verbose

Print each package name as it is compile checked.  This helps trace untrapped exceptions.

It is common for the first few packages to take a disproportionate amount of time as they bring in all the core libraries.  Therefore, core libraries will often take no time as they have already been "used" by another package.

=item --help -?

This help text

=back

=head1 DESCRIPTION

This performs a compile check on a Perl monolith repository.

Lazily including modules is a common practice that provide memory and startup
improvements.  Unfortunately, this also means that a service can be started that
contained syntax and strictures errors that only get discovered at runtime.

This script therefore creates a startup file that uses all modules in a code base
so that they can be compile checked together.

=head1 AUTHOR

Written by Miller

=cut
