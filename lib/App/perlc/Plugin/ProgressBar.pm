package App::perlc::Plugin::ProgressBar;

use strict;
use warnings;

use parent 'App::perlc::Plugin';

# Just for fun: a progress bar on STDERR, when a terminal, while the generated
# script uses each package.  Observing hooks only, so the check is unchanged.

my $BAR_WIDTH = 20;

# Bar over the line, naming the package, so a slow or hanging one shows.
# Progress is lib dir's packages loaded so far, as a use loads others with
# it.  Capped: ignored packages count too, if something loads them.
sub on_runtime_preprocess_use {
    my ( $self, $file_being_checked ) = @_;

    $self->{used_count}++;

    if ( -t STDERR ) {    ## no critic (ProhibitInteractiveTest) STDERR a terminal, not an interactive session
        my $package_count = $self->runtime->package_count;

        # Trailing "/", so lib dir /x/lib doesn't take in /x/library
        my $lib_dir_prefix = $self->runtime->lib_path . '/';

        my $loaded_count = grep { defined && index( $_, $lib_dir_prefix ) == 0 } values %INC;
        $loaded_count = $package_count if $loaded_count > $package_count;

        my $filled_width = int( $BAR_WIDTH * $loaded_count / $package_count );
        my $bar          = '#' x $filled_width . ' ' x ( $BAR_WIDTH - $filled_width );

        print STDERR "\r\e[K[$bar] $loaded_count/$package_count @{[ $file_being_checked->pkg ]}";
    }

    return;
}

# Erased after the last use, leaving perl -wc's output as it was
sub on_runtime_postprocess_use {
    my ($self) = @_;

    if ( -t STDERR && $self->{used_count} == $self->runtime->package_count ) {    ## no critic (ProhibitInteractiveTest) as above
        print STDERR "\r\e[K";
    }

    return;
}

1;

__END__

=head1 NAME

App::perlc::Plugin::ProgressBar - Draw a progress bar during the compile check, just for fun

=head1 SYNOPSIS

    perlc --plugin App::perlc::Plugin::ProgressBar

=head1 DESCRIPTION

Draws a progress bar on STDERR, when it is a terminal, naming the package being used.  The bar is erased after the last package.  It does not work with --verbose, and a warning or failure prints on the bar's line.

=head1 SEE ALSO

L<App::perlc::Plugin>, L<perlc>

=head1 AUTHOR

Miller Hall

=cut
