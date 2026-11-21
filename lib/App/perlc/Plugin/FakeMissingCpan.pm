package App::perlc::Plugin::FakeMissingCpan;

use strict;
use warnings;

use Data::Dump qw(pp);
use Pod::Usage qw(pod2usage);

# Circular: App::perlc also uses this package; only needed at runtime
use App::perlc ();
use App::perlc::Util qw(perl_pkg_to_file);

use parent 'App::perlc::Plugin';

# Each config a CPAN package to fake, so a new dependency not yet installed
# doesn't break the compile check.  Fake ignores import and method calls,
# constructs empty objects, warns on each use.

sub new {
    my $class = shift;

    my $plugin = $class->SUPER::new;
    $plugin->{quiet} = 0;

    return $plugin;
}

# Silence warnings when a faked package used
sub quiet {
    my ( $self, @quiet ) = @_;

    if (@quiet) {
        ( $self->{quiet} ) = @quiet;
    }

    return $self->{quiet};
}

# Validate each package as added, so a bad option fails before test script built
sub add_config {
    my ( $self, $pkg ) = @_;

    if ( $pkg !~ /\A[A-Za-z_]\w*(?:::\w+)*\z/x ) {
        pod2usage( -msg => "--fake-missing-cpan $pkg is not a package name", -verbose => 0 );
    }

    # Only packages outside the lib dir may be faked, including any within one of
    # its top-level namespaces
    my $lib_path    = App::perlc->instance->lib_path;
    my ($top_level) = split /::/, $pkg;

    if (   $lib_path->child( perl_pkg_to_file($pkg) )->exists
        || $lib_path->child($top_level)->is_dir
        || $lib_path->child("$top_level.pm")->is_file )
    {
        pod2usage(
            -msg     => "--fake-missing-cpan $pkg is within a namespace of the lib directory, only CPAN modules may be faked",
            -verbose => 0,
        );
    }

    return $self->SUPER::add_config($pkg);
}

# Define fakes before any package used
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

    # add_config validated the package name, so safe to interpolate
    my $code = <<"END_OF_FAKE";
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
END_OF_FAKE

    eval $code or die "Unable to fake --fake-missing-cpan $pkg: $@";    ## no critic (ProhibitStringyEval)

    return;
}

1;

__END__
