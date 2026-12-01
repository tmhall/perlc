package App::perlc::LibPath;

use strict;
use warnings;

use File::Spec ();

use App::perlc::Util qw(lazy_confess);

# Lib dir being checked, for build and runtime alike: the build sets it from
# the options, the generated script from its header

my $lib_path;

# Absolute, so the same dir whatever the cwd, in messages and the generated
# script
sub set_lib_path {
    my ( $class, $given_lib_path ) = @_;

    $lib_path = defined $given_lib_path ? File::Spec->rel2abs($given_lib_path) : undef;

    return;
}

sub lib_path {
    return $lib_path // lazy_confess('App::perlc::LibPath lib_path is read before it is set');
}

1;
