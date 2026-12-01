package App::perlc::PluginRuntime;

use strict;
use warnings;

use App::perlc::LibPath;
use App::perlc::Util qw(lazy_confess);

# What runtime plugins see of the generated script's run, as $self->runtime:
# only what App::perlc::Plugin documents, not App::perlc::Runtime itself

sub new {
    my ( $class, %args ) = @_;

    my $runtime = delete $args{runtime} // lazy_confess('runtime is required');

    lazy_confess("Unrecognized parameters: @{[ keys %args ]}") if keys %args;

    my $plugin_runtime = bless { runtime => $runtime }, $class;

    return $plugin_runtime;
}

sub lib_path {
    return App::perlc::LibPath::lib_path();
}

sub package_count {
    my $self = shift;

    return $self->{runtime}->package_count;
}

1;
