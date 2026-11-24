package App::perlc::Plugin::WarnWithStackTrace;

use strict;
use warnings;

use Carp ();

use parent 'App::perlc::Plugin';

# Stack trace on each warning, to track down its source
sub on_runtime_preprocess_use {
    my ( $self, $file_being_checked ) = @_;

    # Full override.  Not local
    $SIG{__WARN__} = sub {    ## no critic (RequireLocalizedPunctuationVars)
        my $warning  = "@_";
        my $longmess = Carp::longmess();
        print STDERR "$warning - $longmess\n";
    };

    return;
}

1;

__END__
