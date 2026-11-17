package App::perlc::Meta::Attribute::Trait::Savable;

use strict;
use warnings;

use Moose::Role;

use namespace::autoclean;

# CLI option savable as a repo default with --config-add: traits => ['Savable'].
# Only options changing the compile check's behavior: not --repository (implied
# by the .perlcrc's location), nor display-only ones like --verbose.  CLI
# merge_cli and remove_cli apply only these to the savable defaults.
Moose::Util::meta_attribute_alias('Savable');

1;

__END__
