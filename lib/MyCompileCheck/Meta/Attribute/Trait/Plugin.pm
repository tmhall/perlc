package MyCompileCheck::Meta::Attribute::Trait::Plugin;

use strict;
use warnings;

use Moose::Role;

use namespace::autoclean;

# A CLI option that is implemented as a plugin.  Add the trait with
# traits => ['Plugin'] and name the module with plugin_module.  A true value
# adds the plugin, and each element of an ArrayRef value adds it with that
# configuration.
Moose::Util::meta_attribute_alias('Plugin');

has 'plugin_module' => (
    is       => 'ro',
    isa      => 'Str',
    required => 1,
);

1;

__END__
