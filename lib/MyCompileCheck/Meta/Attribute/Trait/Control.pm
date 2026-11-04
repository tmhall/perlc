package MyCompileCheck::Meta::Attribute::Trait::Control;

use strict;
use warnings;

use Moose::Role;

use namespace::autoclean;

# A CLI option that controls how the compile check is run, such as which
# repository or which config action, rather than what is checked.  Add the
# trait with traits => ['Control'].  It may be given alongside savable options,
# such as with --config-add, but is never merged into or removed from the
# savable defaults by CLI merge_cli and remove_cli.
Moose::Util::meta_attribute_alias('Control');

1;

__END__
