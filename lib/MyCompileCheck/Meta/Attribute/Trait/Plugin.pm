package MyCompileCheck::Meta::Attribute::Trait::Plugin;

use strict;
use warnings;

use Moose::Role;

use namespace::autoclean;

# A CLI option that is implemented as a plugin.  Add the trait with
# traits => ['Plugin'] and name the module with plugin_module.  A true value
# adds the plugin, and each element of an ArrayRef value adds it with that
# configuration.  Alternatively, name an attribute of the plugin with
# plugin_attribute, and the value of the option is set on it instead, which
# lets an option change how a plugin behaves without adding configuration.
Moose::Util::meta_attribute_alias('Plugin');

has 'plugin_module' => (
    is       => 'ro',
    isa      => 'Str',
    required => 1,
);

has 'plugin_attribute' => (
    is        => 'ro',
    isa       => 'Str',
    predicate => 'has_plugin_attribute',
);

1;

__END__
