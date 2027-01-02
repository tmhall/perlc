package App::perlc::LibCandidate::SourceRules;

use strict;
use warnings;

use Carp qw(confess);

use App::perlc::OO;

# What is allowed of a lib candidate, by its source: what led perlc to the dir.  --lib and
# @INC name a dir, so perlc trusts it to be the one holding packages.  From the cwd, it is
# only a guess.

# ------------------------------------------------------------------------------
# Class methods

my $RULES_FOR_SOURCE;    # One instance per source, made on first use

# The rules for $source: cli, cwd or inc.  See source in App::perlc::LibCandidate
sub for_source {
    my ( $class, $source ) = @_;

    $RULES_FOR_SOURCE ||= {
        cli => $class->new(
            allows_perlcrc_for_child             => 0,
            allows_other_dir_owner               => 1,
            allows_other_owner_of_perlcrc_in_dir => 1,
            requires_current_namespaces          => 0,
        ),
        cwd => $class->new(
            allows_perlcrc_for_child             => 1,
            allows_other_dir_owner               => 0,
            allows_other_owner_of_perlcrc_in_dir => 0,
            requires_current_namespaces          => 0,
        ),
        inc => $class->new(
            allows_perlcrc_for_child             => 0,
            allows_other_dir_owner               => 1,
            allows_other_owner_of_perlcrc_in_dir => 0,
            requires_current_namespaces          => 1,
        ),
    };

    my $rules = $RULES_FOR_SOURCE->{$source}
        or confess "Unrecognized source: $source";

    return $rules;
}

# ------------------------------------------------------------------------------
# Fields

# Whether the .perlcrc in the dir may be for a child of it.  If not, either the source or
# the file is wrong
has allows_perlcrc_for_child => ( required => 1 );

# Whether the dir may be another user's, as perl -c runs code in it
has allows_other_dir_owner => ( required => 1 );

# Whether the .perlcrc in the dir may be another user's, as it can run commands.  --lib
# vouches for what is in the dir.  One in the parent never may
has allows_other_owner_of_perlcrc_in_dir => ( required => 1 );

# Whether a .perlcrc whose saved namespaces are out of date is an error.  One in @INC was
# probably installed by mistake with the modules, beside others.  For the rest, App::perlc
# only warns, once the lib dir is chosen
has requires_current_namespaces => ( required => 1 );

1;
