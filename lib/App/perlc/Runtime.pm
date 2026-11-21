package App::perlc::Runtime;

use strict;
use warnings;

use Carp qw(confess);
use Cwd        ();
use File::Spec ();
use lib        ();

use App::perlc::RelativeFile;
use App::perlc::Util qw(perl_pkg_to_file);

# Checked process's side of perlc, without App::perlc: the lib dir the build
# sets, and the test script's hooks
#
#     my $perlc = App::perlc::Runtime->new( lib_dir => $lib_dir, plugins => \@plugins );
#     $perlc->on_setup;

my $lib_path;

# Hooks the test script calls; plugins with one are written into it
sub RUNTIME_HOOKS {
    return qw(
        on_setup
        on_namespace_start
        on_preprocess_use
        on_postprocess_use
    );
}

# Absolute, so the same dir whatever the cwd, in messages and the test script
sub set_lib_path {
    my ( $class, $given_lib_path ) = @_;

    $lib_path = defined $given_lib_path ? File::Spec->rel2abs($given_lib_path) : undef;

    return;
}

sub lib_path {
    return $lib_path // confess 'App::perlc::Runtime lib_path is read before the build sets it';
}

# plugins: instances the build stored, in hook call order; each becomes its
# class's instance
sub new {
    my ( $class, %args ) = @_;

    my $lib_dir = delete $args{lib_dir} // confess 'lib_dir is required';
    my $plugins = delete $args{plugins} // confess 'plugins is required';

    confess "Unrecognized parameters: @{[ keys %args ]}" if keys %args;

    $class->set_lib_path($lib_dir);

    # Lib dir in @INC, so custom plugins load
    lib->import( Cwd::abs_path( $class->lib_path ) );

    for my $plugin (@$plugins) {
        my $plugin_class = ref $plugin;

        require( perl_pkg_to_file($plugin_class) );
        $plugin_class->set_instance($plugin);
    }

    my $runtime = bless { plugins => $plugins }, $class;

    return $runtime;
}

sub on_setup {
    my $self = shift;

    $self->dispatch_hook('on_setup');

    return;
}

sub on_namespace_start {
    my ( $self, $namespace ) = @_;

    my $relative_file = App::perlc::RelativeFile->new( pkg => $namespace );

    $self->dispatch_hook( 'on_namespace_start', $relative_file );

    return;
}

# Package found here: relative_file_at_line must be called from test script
sub on_preprocess_use {
    my $self = shift;

    my $relative_file = $self->relative_file_at_line();

    $self->dispatch_hook( 'on_preprocess_use', $relative_file );

    return;
}

sub on_postprocess_use {
    my $self = shift;

    my $relative_file = $self->relative_file_at_line();

    die "Package not loaded @{[ $relative_file->pkg ]}\n" if !$INC{ $relative_file->file };

    $self->dispatch_hook( 'on_postprocess_use', $relative_file );

    return;
}

# Call hook on each plugin implementing it
sub dispatch_hook {
    my ( $self, $hook, @args ) = @_;

    for my $plugin ( grep { $_->can($hook) } @{ $self->{plugins} } ) {
        $plugin->$hook(@args);
    }

    return;
}

# Package used at calling line of test script
sub relative_file_at_line {
    my $self = shift;

    my ( undef, $script_file, $linenum ) = caller(1);

    my $script_lines = $self->{script_lines} //= do {
        open my $fh, '<', $script_file
            or die "Can't read $script_file: $!\n";

        my @lines = <$fh>;
        close $fh
            or die "Can't close $script_file: $!\n";

        \@lines;
    };

    my $line = $script_lines->[ $linenum - 1 ];

    my ($pkgname) = $line =~ / use (\S+)/
        or die "Can't find pkg at line $linenum: $line\n";

    return App::perlc::RelativeFile->new( pkg => $pkgname );
}

1;

__END__
