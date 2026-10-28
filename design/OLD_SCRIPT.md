# NAME

perlc - Run perl -c on a constructed startup file for a perl repository

# SYNOPSIS

./perlc

# DESCRIPTION

This performs a compile check on a Perl repository.

Lazily including modules is a common practice that provide memory and startup improvements.  Unfortunately, this also means that a service can be started that contained syntax and strictures errors that only get discovered at runtime.

This script therefore creates a startup file that uses all modules in a code base so that they can be compile checked together.

This script also verifies that "use strict" is included in all modules within our system, although PerlCritic is probably the better way to verify this.

# OPTIONS

## &check; --ignore -i &lt;Package::Name&gt;

<!-- new --fake-missing-cpan -->

Temporarily ignore the requirement of a new CPAN Module.

Sometimes updating the codebase breaks compile checking because someone added the requirement of a new CPAN module.  Since we don't necessary want to require breaking someone's workflow to update their Perl, this option lets someone temporarily ignore the include of an external resource so they can still compile check the rest of the source.

Can also be specified via the ENV variable PERLC_IGNORE.

    export PERLC_IGNORE=Fake::Include,Another::Fake::Include

## &check; --no-db

<!-- --env-override-cmd and --config-option -->

Temporarily reconfigure the repository to point to a testing database.

## &check; --no-soap

<!-- --ignore and --config-option -->

By default, all modules will be compile checked.  However, one can speed up perlc by skipping the Soap modules.

## &check; --quiet -q

<!-- --quietly-fake-missing-cpan -->

Suppress warning messages about ignored packages.

## &check; --verbose -v

<!-- --verbose -->

Print each package name before using.

## &check; --warn_with_stack_trace

<!-- --warn-with-stack-trace -->

Trap perl warnings so that we can add a stack trace to them.  This can help with tracking down the cause, especially if the warning is coming from within a CPAN module.

## &check; --help -?

<!-- --help -->

This help text

# Other Configuration

## &check; .perlcignore

<!-- --ignore and --config-save -->

Include a list of all files and directories to ignore in the current directory.

## &check; @STATIC_EXCEPTIONS

<!-- --ignore and --config-save -->

A hardcoded list of files to ignore.  This was originally created because of a QA module performed operations in a BEGIN block which led to unwanted behavior during a simple compile check.

## &check; $BREADCRUMB_PACKAGE

<!-- --config-save -->

We created a fake package to be able to easily determine the path of the currently @INC linked repostory.

## &check; @SPECIAL_NAMESPACES

<!-- --isolated-namespace and --config-save -->

These are directories that should not be used by any other part of the code base.

This was originally created for the QA directory, as our standards for QA modules were lower than the rest of the code base.  Additionally, there is no reason for QA behavior to be leveraged by the primary services.

Eventually this also covered some microservices that shouldn't be used by the rest of the code base.

# Behavior

## Cannot --ignore packages within the repository, only cpan modules.

## Purge old temporary files after 6 hours

## Determine the repository directory via the CWD or INC

* Choose CWD if found (issue a warning if differs from INC)
* Choose INC if found (issue a warning about lack of cwd reference)
* Die if no CWD or INC

## Temporary test script based off branch name

## Runner - post process each use to verify use strict was used.

## Builder - filtering and sorting

## Runner - using a ENV to override qa package limiting behavior.

This should have been done as a whitelist instead within the qa package that simply allowed the RealBin to be a built compile check script.

-----

* &check; Confirmed that behavior can be duplicated in new design.  Specifics are described in an html comment.
