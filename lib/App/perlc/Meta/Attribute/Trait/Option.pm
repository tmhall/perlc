package App::perlc::Meta::Attribute::Trait::Option;

use strict;
use warnings;

use Carp qw(confess);
use Moose::Role;

use namespace::autoclean;

# Every App::perlc::CLI field, applied by its Moose::Util::MetaRole call, so
# not listed in traits.  help_flag, from MooseX::Getopt's role, added by has '+help_flag'.
Moose::Util::meta_attribute_alias('Option');

# Command line option without dashes, for messages
sub option_name {
    my $cli_field = shift;

    my $option_name = $cli_field->can('has_cmd_flag') && $cli_field->has_cmd_flag ? $cli_field->cmd_flag : $cli_field->name;

    return $option_name;
}

# Every flag for the option, without dashes: its name, then its aliases.
# MooseX::Getopt leaves cmd_aliases undef when unset.
sub cmd_flags {
    my $cli_field = shift;

    my @cmd_flags = ( $cli_field->option_name );

    push @cmd_flags, @{ $cli_field->cmd_aliases // [] } if $cli_field->can('cmd_aliases');

    return @cmd_flags;
}

# Getopt::Long spec, from the flags and the type: Bool name|alias!, Str
# name|alias=s, ArrayRef[Str] name|alias=s@
sub getopt_spec {
    my $cli_field = shift;

    my $flags = join '|', $cli_field->cmd_flags;
    my $type  = $cli_field->type_constraint;

    my $getopt_spec
        = !$type                               ? confess "No type for option @{[ $cli_field->name ]}"
        : $type->is_a_type_of('Bool')          ? "$flags!"
        : $type->is_a_type_of('Str')           ? "$flags=s"
        : $type->is_a_type_of('ArrayRef[Str]') ? "$flags=s@"
        :                                        confess "No Getopt::Long spec for option @{[ $cli_field->name ]}'s type $type";

    return $getopt_spec;
}

# True if option given to $cli.  A field is set only when given; an empty list,
# as from a hand-edited ignore: [], is not given
sub is_specified {
    my ( $cli_field, $cli ) = @_;

    return 0 if !$cli_field->has_value($cli);

    my $value        = $cli_field->get_value($cli);
    my $is_specified = ref $value eq 'ARRAY' ? scalar @$value : defined $value;

    return $is_specified;
}

1;

__END__
