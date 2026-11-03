package MyCompileCheck::Plugin::Verbose;

use strict;
use warnings;

use MooseX::Singleton;

with 'MyCompileCheck::Plugin';

use namespace::autoclean;

# Display the title
sub on_preprocess_use {
    my ( $self, $pkgname ) = @_;

    print "    $pkgname\n";

    return;
}

1;

__END__
