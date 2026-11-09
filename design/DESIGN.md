# NAME

perlc - Run perl -c on a constructed startup file for a perl repository

# SYNOPSIS

./perlc

# DESCRIPTION

Perform a compile check on a Perl repository.

This script creates a startup file that uses all modules in a code base so that they can be compile checked together.

# OPTIONS

## --config-delete

Delete the saved configuration, whether for the whole repository or for a specific 

--config-option

## --config-description &lt;description&gt;

The description of the specified --config-option that is returned by --config-list.

## --config-list

List the custom command line options and their descriptions.

## --config-option &lt;command line option to trigger configuration&gt;

Sometimes we want to be able to save a specific configuration to be optionally executed.  

Some examples of that are sections of the code base to be ignored during compile checking if they are not changed often and take a long time to verify.  Another would be some optional ENV overrides to be able to reconfigure the repo to, for example, point to a testing database.

## --config-save

Save this configuration for the specified repository.

This can be done in a global sense for the repository or in an optional sense if it is tied to a specific --config-option.

For configuration options that are arrays, this always does a merge and not an overwrite.

These configuration is saved in json format in the .perlcrc file that is a sibling of the repository directory.

## --env-override-cmd &lt;script&gt;

Same as --env-override-json, except that it invokes a command get the json for ENV overrides

## --env-override-json &lt;json hash&gt;

Specific key/value pairs to set in the %ENV hash to result on a configuration change.

## --fake-missing-cpan &lt;Package::Name&gt;

This is a development tool to temporarily ignore the use requirement of a new CPAN Module.

Sometimes pulling the latest code breaks compile checking because of newly introduced CPAN module dependencies.  To avoid breaking a developer's workflow, this option lets someone temporarily fake a missing CPAN module when compile checking their local repository.

Can also be specified via the ENV variable PERLC_FAKE_MISSING_CPAN.

    export PERLC_FAKE_MISSING_CPAN=Fake::Include,Another::Fake::Include

Whenever an faked module is used during compile check, we will output a warning.  We only allow a developer to fake a module that is outside of the repository and does not use a package namespace equivalent to the repo.

## --ignore &lt;file, dir, package or namespace&gt;

Ignore the specified file, directory, package, or namespace.

Sometimes a directory is for development purposes only is not used by anything.  Therefore it is reasonable to skip it entirely.

Additionally, sometimes a package is designed to perform runtime operations in a BEGIN block.  This is probably poor design, but let's still enable a compile check to skip such a fragile package.

To specify a namespace simply suffix the package with "::" to indicate a wildcard.  This covers the packages beneath it, but not the package of the same name, so Foo::Bar:: skips Foo::Bar::Baz but not Foo::Bar.

Anything containing a "/" or ending in ".pm" is treated as a path, which must be relative to the repository regardless of the CWD.  Absolute paths and paths containing ".." are rejected.  A directory in the top of the repository therefore needs a trailing slash, as QA/ is a directory and QA is a package.

An ignored package is only left out of the startup file.  It will still be loaded if another package uses it.

## --isolated-namespace or --defer &lt;Package or Namespace&gt;

Compile modules under NAMESPACE after all others and throw an exception if they were already loaded by other code.

A useful example of this would be a QA specific directory to hold code that should only be used by QA scripts and not by primary services.  Or alternatively, any microservice specific code that should not be used by other parts of the codebase.

## --name <Name for the generated script>

Suffix for the generated script that is compile checked.

If the --repository dir is within a git repo, the branch name will be used as default.  Otherwise, a random name is used.

## --plugin <Module=Optional String Configuration>

Add a Plugin to the compile check script.

It should implement any of the following hooks: on_setup, on_filter, on_sort, on_namespace_start, on_preprocess_use, on_postprocess_use.

A plugin implementing on_filter( @relative_files ) is given the packages and directories of each directory as App::perlc::RelativeFile objects, and returns only those that should be used.  Each plugin receives what the previous one kept, and filtering out a directory also skips everything beneath it.

A plugin implementing on_sort( $relative_file_a, $relative_file_b ) must also implement sort_priority, returning a static integer.  The on_sort hooks are called by sort_priority descending, and the first non-zero result decides the order.  A natural sort is the final fallback.

The plugin architecture is also how many of the hardcoded features in perlc are implemented.

## --quietly-fake-missing-cpan

Silence the warnings when a faked cpan module is used.

## --repository, --lib &lt;directory&gt;

The lib directory to compile check.  When not given, it is found from the CWD: the nearest directory with a saved .perlcrc, or else the directory holding most of the modules in the enclosing git repository.  Outside of both, a saved .perlcrc in @INC is used.

## --warn-with-stack-trace

Intercept all warnings and force them to include a stack trace.

This is a debugging tool to help trace the source of a compile-time warning which can often be within a fragile cpan module.

## --verbose

Print each package name as it is compile checked.  This helps trace untrapped exceptions.

It is common for the first few packages to take a disproportionate amount of time as they bring in all the core libraries.  Therefore, core libraries will often take no time as they have already been "used" by another package.

## --help -?

This help text

## --man

The full documentation, including the description
