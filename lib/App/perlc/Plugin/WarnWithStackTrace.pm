package App::perlc::Plugin::WarnWithStackTrace;

use strict;
use warnings;

use Carp ();
use MooseX::Singleton;

with 'App::perlc::Plugin';

use namespace::autoclean;

# Stack trace on each warning, to track down its source
sub on_preprocess_use {
    my ( $self, $relative_file ) = @_;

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
