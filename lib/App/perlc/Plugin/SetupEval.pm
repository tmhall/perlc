package App::perlc::Plugin::SetupEval;

use strict;
use warnings;

use App::perlc::Runtime;
use App::perlc::Util qw(cmd_output);

use parent 'App::perlc::Plugin';

# Each config a shell command printing Perl code.  Code evals as test script
# starts, before any package used.  Command runs from lib dir, only then, never
# at build: checking the code would mean running it twice.

sub on_setup {
    my $self = shift;

    for my $cmd ( @{ $self->config } ) {
        my $code = eval { cmd_output( cmd => $cmd, working_dir => App::perlc::Runtime->lib_path ) } // die "--setup-eval-cmd $@";

        eval_in_main($code)
            or die "--setup-eval-cmd $cmd printed code that failed: $@";
    }

    return;
}

# As do FILE: no strict, warnings or lexicals of this file, package main.
# Code read from $_[0], so no lexical of its own either.
sub eval_in_main {
    no strict;      ## no critic (ProhibitNoStrict) the code brings its own pragmas, as a file would
    no warnings;    ## no critic (ProhibitNoWarnings) the code brings its own pragmas, as a file would

    return eval "package main;\n#line 1 \"setup-eval-cmd output\"\n$_[0]\n;1";    ## no critic (ProhibitStringyEval) running the printed code is the point
}

1;

__END__
