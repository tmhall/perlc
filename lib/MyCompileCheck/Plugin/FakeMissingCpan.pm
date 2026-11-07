package MyCompileCheck::Plugin::FakeMissingCpan;

use strict;
use warnings;

use Data::Dump qw(pp);
use MooseX::Singleton;
use Pod::Usage qw(pod2usage);

# Circular, as MyCompileCheck also uses this package, but only needed at runtime
use MyCompileCheck ();
use MyCompileCheck::Util qw(perl_pkg_to_file);

with 'MyCompileCheck::Plugin';

use namespace::autoclean;

# Each config is a CPAN package to fake, so that a newly added dependency that
# is not yet installed does not break the compile check.  The fake package
# ignores its import, constructs empty objects, and ignores any method call,
# warning each time it is used.

# Silence the warnings when a faked package is used
has 'quiet' => (
    is      => 'rw',
    isa     => 'Bool',
    default => 0,
);

# Validate as each package is added, so a bad option fails before the test script is built
around 'add_config' => sub {
    my ( $orig, $self, $pkg ) = @_;

    if ( $pkg !~ /\A[A-Za-z_]\w*(?:::\w+)*\z/ ) {
        pod2usage( -msg => "--fake-missing-cpan $pkg is not a package name", -verbose => 0 );
    }

    # Only packages outside of the repository may be faked, including any
    # within a top level namespace of the repository
    my $repository_path = MyCompileCheck->instance->repository_path;
    my ($top_level)     = split /::/, $pkg;

    if (   $repository_path->child( perl_pkg_to_file($pkg) )->exists
        || $repository_path->child($top_level)->is_dir
        || $repository_path->child("$top_level.pm")->is_file )
    {
        pod2usage(
            -msg     => "--fake-missing-cpan $pkg is within the namespace of the repository, only CPAN modules may be faked",
            -verbose => 0,
        );
    }

    return $self->$orig($pkg);
};

# Define the fake packages before any package is used
sub on_setup {
    my $self = shift;

    my %is_seen;

    for my $pkg ( grep { !$is_seen{$_}++ } @{ $self->config } ) {
        $self->fake_package($pkg);
    }

    return;
}

sub fake_package {
    my ( $self, $pkg ) = @_;

    my $file  = perl_pkg_to_file($pkg);
    my $quiet = $self->quiet ? 1 : 0;

    # The package name is validated by add_config, so it is safe to interpolate
    my $code = <<"EoFAKE";
package $pkg;

sub _shortmess {
    return if $quiet;
    my \$msg = shift;
    my ( \$pkg, \$file, \$line ) = caller(1);
    warn "        warning: \$msg at \$pkg line \$line\\n";
}

sub import {
    _shortmess( @{[ pp("Ignoring use of $pkg") ]} );
}

sub new {
    _shortmess( @{[ pp("Faking constructor $pkg->new()") ]} );
    return bless {}, @{[ pp($pkg) ]};
}

sub DESTROY {
}

our \$AUTOLOAD;
sub AUTOLOAD {
    _shortmess("Ignoring call to \$AUTOLOAD");
}

\$INC{@{[ pp($file) ]}} = 'fake_inc';

1;
EoFAKE

    eval $code or die "Unable to fake --fake-missing-cpan $pkg: $@";    ## no critic (ProhibitStringyEval)

    return;
}

1;

__END__
