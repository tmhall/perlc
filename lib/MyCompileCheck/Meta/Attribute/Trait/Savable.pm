package MyCompileCheck::Meta::Attribute::Trait::Savable;

use strict;
use warnings;

use Moose::Role;

use namespace::autoclean;

# A CLI option that can be saved as a default for the repository with
# --config-add.  Add the trait with traits => ['Savable'].  Only options that
# change the behavior of the compile check should be savable, so not
# --repository, which is implied by where the .perlcrc is, nor display only
# options like --verbose.  CLI add_savable and subtract_savable merge only these.
Moose::Util::meta_attribute_alias('Savable');

1;

__END__
