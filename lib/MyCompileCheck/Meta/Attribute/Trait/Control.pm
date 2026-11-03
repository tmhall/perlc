package MyCompileCheck::Meta::Attribute::Trait::Control;

use strict;
use warnings;

use Moose::Role;

use namespace::autoclean;

# A CLI option that controls how the compile check is run, such as which
# repository or which config action, rather than what is checked.  Add the
# trait with traits => ['Control'].  It may be given alongside savable options,
# such as with --config-add, but is never merged or saved by CLI add_savable
# and subtract_savable.
Moose::Util::meta_attribute_alias('Control');

1;

__END__
