package MyCompileCheck::Plugin::Verbose;

use strict;
use warnings;

use MooseX::Singleton;

with 'MyCompileCheck::Plugin';

use namespace::autoclean;

# Display the title
sub on_preprocess_use {
    my ( $self, $relative_file ) = @_;

    print "    @{[ $relative_file->pkg ]}\n";

    return;
}

1;

__END__
