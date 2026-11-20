package App::perlc::Meta::Attribute::Trait::Control;

use strict;
use warnings;

use Moose::Role;

use namespace::autoclean;

# CLI option controlling how the check runs (which lib dir, which config action),
# not what is checked.  traits => ['Control'].  May be given with savable
# options, as with --config-add, but CLI merge_cli and remove_cli never merge it
# into or remove it from the savable defaults.
Moose::Util::meta_attribute_alias('Control');

1;

__END__
