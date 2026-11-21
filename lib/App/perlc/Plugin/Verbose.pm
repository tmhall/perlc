package App::perlc::Plugin::Verbose;

use strict;
use warnings;

use parent 'App::perlc::Plugin';

# Display the title
sub on_preprocess_use {
    my ( $self, $relative_file ) = @_;

    print "    @{[ $relative_file->pkg ]}\n";

    return;
}

1;

__END__
