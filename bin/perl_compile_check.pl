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

    if ( $perlc_builder->cli_final->test_script ) {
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

=item --config-add

Save the given options as defaults for the repository, then exit without running the compile check.  The saved defaults are applied every time the repository is compile checked.

    --config-add --ignore QA/ --ignore Legacy::

For options that can be given multiple times, this always does a merge and not an overwrite, and a value already saved is not added again.  For the others, the new value replaces the saved one.  Giving an option that cannot be saved, such as --verbose, is an error.

When the compile check runs, the command line wins over the saved defaults.  Saved values come before those on the command line, so a command line value wins for the same --env-override key, and --name on the command line wins over a saved one.

The options are validated before they are saved, such as an --ignore needing to match something.

The configuration is saved in yaml format in the .perlcrc file in the repository directory, with each value of an option that can be given multiple times on its own line.

=item --config-delete

Delete only the given options from the saved defaults, then exit without running the compile check.  Each value must already be saved.

    --config-delete --ignore Legacy::

With --config-option, this deletes from that config option instead.  Given only the --config-option, the whole config option is deleted.

    --config-delete --config-option no-soap

=item --config-description <description>

The description of the --config-option, which is shown by --config-list.  Only given with --config-add, and required when the config option is new.  Given without any other options, this changes only the description.

    --config-add --config-option no-soap --config-description 'Skip the Soap modules, which are slow and rarely change'

=item --config-list

List the saved defaults for the repository as command line options, then exit without running the compile check.  Each config option follows, with its description and its own options indented beneath it.

With --config-option, only that config option is listed.

=item --config-option <custom command line option to trigger configuration>

Sometimes we want to be able to save a specific configuration to be optionally executed.

Some examples of that are sections of the code base to be ignored during compile checking if they are not changed often and take a long time to verify.  Another would be some optional ENV overrides to be able to reconfigure the repo to, for example, point to a testing database.

With --config-add, --config-delete, or --config-list, this acts on the options saved for the custom option rather than on the defaults for the repository.

    --config-add --config-option no-soap --config-description 'Skip the Soap modules' --ignore Soap::
    --config-add --config-option testdb --config-description 'Point to the test db' --env-override-cmd './bin/testdb_env.sh'

The saved options then apply only when the custom option is given, the same as the defaults do otherwise.  They come after the defaults and before the rest of the command line, in the order the custom options are given.

    ./perl_compile_check.pl --no-soap --testdb

The name may be given with or without its leading dashes.  It may only contain letters, numbers, underscores, and dashes, and it cannot be an existing option or an abbreviation of one, such as --verb for --verbose.  A custom option must be given in full on the command line, and any other unknown option is an error.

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

=item --fake-missing-cpan <Package::Name>

This is a development tool to temporarily ignore the use requirement of a new CPAN Module.

Sometimes pulling the latest code breaks compile checking because of newly introduced CPAN module dependencies.  To avoid breaking a developer's workflow, this option lets someone temporarily fake a missing CPAN module when compile checking their local repository.

Whenever a faked module is used during compile check, we will output a warning.  We only allow a developer to fake a module that is outside of the repository, and not within any of its top level namespaces.  Can be specified multiple times.

    --fake-missing-cpan Some::New::Module

The faked package ignores its import, its constructor new() returns an empty object, and any other call is ignored.  It is defined in the generated test script before any package is used, so it also applies when running it by hand from --test-script.

=item --ignore -i <file, dir, package or namespace>

Ignore the specified file, directory, package, or namespace.  Can be specified multiple times.

Sometimes a directory is for development purposes only and is not used by anything.  Therefore it is reasonable to skip it entirely.

Additionally, sometimes a package is designed to perform runtime operations in a BEGIN block.  This is probably poor design, but let's still enable a compile check to skip such a fragile package.

To specify a namespace simply suffix the package with "::" to indicate a wildcard.  This covers the packages beneath it, but not the package of the same name, so Foo::Bar:: skips Foo::Bar::Baz but not Foo::Bar.

Anything containing a "/" or ending in ".pm" is treated as a path, which must be relative to the repository regardless of the CWD.  Absolute paths and paths containing ".." are rejected.  A directory in the top of the repository therefore needs a trailing slash, as QA/ is a directory and QA is a package.

An ignored package is only left out of the startup file.  It will still be loaded if another package uses it.

=item --isolated-namespace or --defer <Namespace>

Compile the specified namespace after the others in its directory, and throw an exception if anything within it was already loaded by other code.  Can be specified multiple times.

    --isolated-namespace QA::

A useful example of this would be a QA specific directory to hold code that should only be used by QA scripts and not by primary services.  Or alternatively, any microservice specific code that should not be used by other parts of the codebase.

The namespace and everything beneath it are compile checked after its sibling packages and namespaces, so a top level namespace is compile checked after everything else.

The value is always a namespace, so Foo::QA is the same as Foo::QA:: and Foo/QA is the same as Foo/QA/.  The package Foo::QA itself is not isolated, and a path ending in ".pm" is an error.  Otherwise it is given and validated the same way as --ignore.

=item --name <Name for the generated script>

Suffix for the generated script that is compile checked.  It may only contain letters, numbers, underscores, dashes, and dots.

If the --repository dir is within a git repo, the branch name will be used as default.  Otherwise, a random name is used.

=item --plugin <Module=Optional String Configuration>

Add a Plugin to the compile check script.

It should implement any of the following hooks: on_setup, on_filter, on_sort, on_namespace_start, on_preprocess_use, on_postprocess_use.

A plugin implementing on_filter( @relative_files ) is given the packages and directories of each directory as MyCompileCheck::RelativeFile objects, and returns only those that should be used.  Each plugin receives what the previous one kept, and filtering out a directory also skips everything beneath it.

A plugin implementing on_sort( $relative_file_a, $relative_file_b ) must also implement sort_priority, returning a static integer.  The on_sort hooks are called by sort_priority descending, and the first non-zero result decides the order.  A natural sort is the final fallback.

The plugin architecture is also how many of the hardcoded features in perl_compile_check are implemented.

=item --quiet-fake-missing-cpan

Silence the warnings that are output whenever a package faked by --fake-missing-cpan is used.  As it only changes what is displayed, it cannot be saved in the .perlcrc.

    --fake-missing-cpan Some::New::Module --quiet-fake-missing-cpan

=item --repository, --lib, --dir <directory>

The lib directory to compile check.

This can be determined dynamically via a combination of the CWD and the INC directories if a configuration state is saved for the repository.

=item --test-script

Print the fully qualified path of the generated test script.

The compile check is not run, so the script can be run or debugged by hand, such as with perl -d.

=item --verbose -v

Print each package name as it is compile checked.  This helps trace untrapped exceptions.

It is common for the first few packages to take a disproportionate amount of time as they bring in all the core libraries.  Therefore, core libraries will often take no time as they have already been "used" by another package.

=item --warn-with-stack-trace

Trap perl warnings so that we can add a stack trace to them.

This can help with tracking down their source, especially if the warning is coming from within a CPAN module.

=item --help -?

A short summary of the options.  Use --man for their full descriptions.

When the repository is known, the config options saved in its .perlcrc are listed after the others, with their descriptions.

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
