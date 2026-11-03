#!/usr/bin/env perl

$VERSION = '0.1';

use strict;
use warnings;

use FindBin qw($Bin);

use lib "$Bin/../lib";

use MyCompileCheck;

main();
exit;

sub main {
    my $perlc_builder = MyCompileCheck->initialize( argv => [@ARGV] );
    my $test_script   = $perlc_builder->build_test_script();

    if ( $perlc_builder->cli->test_script ) {
        print $test_script->absolute, "\n";
        return;
    }

    chdir $test_script->parent;

    exec 'perl', '-wc', $test_script->basename;
}

1;

__END__

=head1 NAME

perl_compile_check.pl - Run perl -c on a constructed startup file

=head1 SYNOPSIS

./perl_compile_check.pl

=head1 OPTIONS

=over 4

=item --env-override-cmd <script>

Same as --env-override-json, except that it invokes a command to get the json hash of ENV overrides.  Can be specified multiple times, and a later command wins for the same key.

    --env-override-cmd './bin/testdb_env.sh --readonly'

The command is run by the shell from the repository directory, so relative paths are relative to the repository regardless of the CWD.  Its STDERR is passed through, and a non-zero exit status is an error.

The command is run when the test script is built and again when it starts, so running it by hand from --test-script picks up the current output.

When the same key is set by both, --env-override-json wins over --env-override-cmd.

=item --env-override-json <json hash>

Specific key/value pairs to set in the %ENV hash to result on a configuration change.  Can be specified multiple times, and a later value for the same key wins.

    --env-override-json '{"DB_HOST":"testdb","DB_PORT":5432,"DB_READONLY":null}'

Values must be strings, numbers, or null.  A null value deletes the key from %ENV.

The overrides are applied in the generated test script before any package is used, so they also apply when running it by hand from --test-script.

=item --ignore <file, dir, package or namespace>

Ignore the specified file, directory, package, or namespace.  Can be specified multiple times.

Sometimes a directory is for development purposes only and is not used by anything.  Therefore it is reasonable to skip it entirely.

Additionally, sometimes a package is designed to perform runtime operations in a BEGIN block.  This is probably poor design, but let's still enable a compile check to skip such a fragile package.

To specify a namespace simply suffix the package with "::" to indicate a wildcard.  This covers the packages beneath it, but not the package of the same name, so Foo::Bar:: skips Foo::Bar::Baz but not Foo::Bar.

Anything containing a "/" or ending in ".pm" is treated as a path, which must be relative to the repository regardless of the CWD.  Absolute paths and paths containing ".." are rejected.  A directory in the top of the repository therefore needs a trailing slash, as QA/ is a directory and QA is a package.

An ignored package is only left out of the startup file.  It will still be loaded if another package uses it.

=item --name <Name for the generated script>

Suffix for the generated script that is compile checked.  It may only contain letters, numbers, underscores, dashes, and dots.

If the --repository dir is within a git repo, the branch name will be used as default.  Otherwise, a random name is used.

=item --plugin <Module=Optional String Configuration>

Add a Plugin to the compile check script.

It should implement any of the following hooks: on_setup, on_namespace_start, on_preprocess_use, on_postprocess_use.

The plugin architecture is also how many of the hardcoded features in perl_compile_check are implemented.

=item --repository, --lib, --dir <directory>

The lib directory to compile check.

This can be determined dynamically via a combination of the CWD and the INC directories if a configuration state is saved for the repository.

=item --test-script

Print the fully qualified path of the generated test script.

The compile check is not run, so the script can be run or debugged by hand, such as with perl -d.

=item --verbose -v

Print each package name as it is compile checked.  This helps trace untrapped exceptions.

It is common for the first few packages to take a disproportionate amount of time as they bring in all the core libraries.  Therefore, core libraries will often take no time as they have already been "used" by another package.

=item --help -?

This help text

=item --man

The full documentation, including the description below

=back

=head1 DESCRIPTION

This performs a compile check on a Perl monolith repository.

Lazily including modules is a common practice that provide memory and startup improvements.  Unfortunately, this also means that a service can be started that contained syntax and strictures errors that only get discovered at runtime.

This script therefore creates a startup file that uses all modules in a code base so that they can be compile checked together.

=head1 AUTHOR

Written by Miller

=cut
