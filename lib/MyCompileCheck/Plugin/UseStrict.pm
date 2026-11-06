package MyCompileCheck::Plugin::UseStrict;

use strict;
use warnings;

use MooseX::Singleton;
use Path::Tiny qw(path);

# Circular, as MyCompileCheck also uses this package, but only needed at runtime
use MyCompileCheck ();
use MyCompileCheck::Util qw(perl_pkg_to_file);

with 'MyCompileCheck::Plugin';

use namespace::autoclean;

# Warn about each package that is used without use strict, by recording each
# file that calls strict::import

# The files that called strict::import, keyed by their path as found in %INC
has 'has_strict' => (
    is      => 'ro',
    isa     => 'HashRef',
    default => sub { {} },
);

# The %INC keys of the repository modules already loaded before on_setup.  They
# called strict::import before it was wrapped, so they cannot be checked.
has 'preloaded' => (
    is      => 'ro',
    isa     => 'HashRef',
    default => sub { {} },
);

# Wrap strict::import before any package is used
sub on_setup {
    my $self = shift;

    $self->save_preloaded();

    my $old_strict = \&strict::import;
    my $has_strict = $self->has_strict;

    no warnings 'redefine';

    *strict::import = sub {
        my ( $pkg, $file, $line ) = caller;

        $has_strict->{$file} = 1;

        goto &$old_strict;
    };

    return;
}

sub save_preloaded {
    my $self = shift;

    my $repository = MyCompileCheck->instance->repository_path->realpath;

    for my $file ( keys %INC ) {
        my $inc_path = $INC{$file};

        # Skip fakes and @INC hooks, which are not files on disk
        next if !defined $inc_path || ref $inc_path || !-f $inc_path;

        $self->preloaded->{$file} = 1 if $repository->subsumes( path($inc_path)->realpath );
    }

    return;
}

sub on_postprocess_use {
    my ( $self, $pkgname ) = @_;

    my $file = perl_pkg_to_file($pkgname);

    if ( !$self->has_strict->{ $INC{$file} } && !$self->preloaded->{$file} ) {
        print STDERR "        warning: no strict in $pkgname\n";
    }

    return;
}

1;

__END__
