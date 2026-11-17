package App::perlc::Meta::Attribute::Trait::Plugin;

use strict;
use warnings;

use Moose::Role;

use namespace::autoclean;

# CLI option implemented as a plugin: traits => ['Plugin'], module named by
# plugin_module.  True value adds the plugin; each element of an ArrayRef adds it
# with that config.  Or plugin_attribute names a plugin attribute the value is
# set on, changing how the plugin behaves without adding config.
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
