package App::perlc::Meta::Attribute::Trait::Control;

use strict;
use warnings;

use Moose::Role;

use namespace::autoclean;

# CLI option controlling how perlc runs (which lib dir, a custom option's
# --description), not what is checked.  traits => ['Control'].  May be given
# with savable options, as to perlc config add, but CLI merge_cli and
# remove_cli never merge it into or remove it from the savable defaults.
Moose::Util::meta_attribute_alias('Control');

1;

__END__
