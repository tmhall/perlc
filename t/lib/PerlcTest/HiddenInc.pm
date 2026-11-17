package PerlcTest::HiddenInc;

use strict;
use warnings;

use Config;

# Loaded into perlc's process by PerlcTest's run_perlc, with -M.  Each dir listed
# in PERLC_TEST_HIDDEN_INC is replaced in @INC by a hook loading modules from it:
# its modules still load, but perlc, looking only at dirs, doesn't see its
# .perlcrc.

my %is_hidden = map { $_ => 1 } split /\Q$Config{path_sep}\E/x, $ENV{PERLC_TEST_HIDDEN_INC} // '';

# Not local, as it is for the whole of perlc's run
@INC = map { !ref && $is_hidden{$_} ? module_loader($_) : $_ } @INC;    ## no critic (RequireLocalizedPunctuationVars)

# @INC hook loading modules from $dir, each with its real path in %INC and as
# its file name, as loading from $dir itself would give
sub module_loader {
    my $dir = shift;

    my $module_loader = sub {
        my ( undef, $file ) = @_;

        my $path = "$dir/$file";
        return if !-f $path;

        # Left open, as perl reads the module from it
        open my $fh, '<', $path or die "Unable to read $path: $!";    ## no critic (RequireBriefOpen)
        $INC{$file} = $path;                                          ## no critic (RequireLocalizedPunctuationVars) as perl would set it

        return ( \qq{#line 1 "$path"\n}, $fh );
    };

    return $module_loader;
}

1;
