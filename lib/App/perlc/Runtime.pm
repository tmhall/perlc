package App::perlc::Runtime;

use strict;
use warnings;

use Carp qw(confess);
use Path::Tiny qw(path);

# Class-level settings the build makes, read in the checked process without
# loading App::perlc

my $lib_path;

# Absolute, so the same dir whatever the cwd, in messages and the test script
sub set_lib_path {
    my ( $class, $given_lib_path ) = @_;

    $lib_path = defined $given_lib_path ? path($given_lib_path)->absolute : undef;

    return;
}

sub lib_path {
    return $lib_path // confess 'App::perlc::Runtime lib_path is read before the build sets it';
}

1;

__END__
