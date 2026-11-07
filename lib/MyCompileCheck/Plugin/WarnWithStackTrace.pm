package MyCompileCheck::Plugin::WarnWithStackTrace;

use strict;
use warnings;

use Carp ();
use MooseX::Singleton;

with 'MyCompileCheck::Plugin';

use namespace::autoclean;

# Add a stack trace to each warning, to help track down its source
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
