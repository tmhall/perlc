package App::perlc::Plugin::UseStrict;

use strict;
use warnings;

use MooseX::Singleton;
use Path::Tiny qw(path);

# Circular: App::perlc also uses this package; only needed at runtime
use App::perlc ();

with 'App::perlc::Plugin';

use namespace::autoclean;

# Warn about each package used without use strict, recording each file that
# calls strict::import

# Files that called strict::import, keyed by %INC path
has 'has_strict' => (
    is      => 'ro',
    isa     => 'HashRef',
    default => sub { {} },
);

# %INC keys of repo modules loaded before on_setup: called strict::import before
# it was wrapped, so can't be checked
has 'preloaded' => (
    is      => 'ro',
    isa     => 'HashRef',
    default => sub { {} },
);

# Wrap strict::import before any package used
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

    my $repository = App::perlc->instance->repository_path->realpath;

    for my $file ( keys %INC ) {
        my $inc_path = $INC{$file};

        # Skip fakes and @INC hooks: not files on disk
        next if !defined $inc_path || ref $inc_path || !-f $inc_path;

        if ( $repository->subsumes( path($inc_path)->realpath ) ) {
            $self->preloaded->{$file} = 1;
        }
    }

    return;
}

sub on_postprocess_use {
    my ( $self, $relative_file ) = @_;

    my $file = $relative_file->file;

    if ( !$self->has_strict->{ $INC{$file} } && !$self->preloaded->{$file} ) {
        print STDERR "        warning: no strict in @{[ $relative_file->pkg ]}\n";
    }

    return;
}

1;

__END__
