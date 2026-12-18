package App::perlc::UsageError;

use strict;
use warnings;

use Scalar::Util qw(blessed);

use overload
    '""'     => sub { $_[0]->message },
    fallback => 1;

sub throw {
    my ( $class, $message ) = @_;

    die bless { message => $message }, $class;
}

sub caught {
    my ( $class, $error ) = @_;

    my $usage_error
        = blessed $error && $error->isa($class)
        ? $error
        : undef;

    return $usage_error;
}

sub message {
    my $self = shift;

    return $self->{message};
}

1;

__END__

=head1 NAME

App::perlc::UsageError - A mistake of the user's, such as a badly formed .perlcrc

=head1 SYNOPSIS

    App::perlc::UsageError->throw("$path must be a yaml hash");

    if ( !eval { $perlc->build_script; 1 } ) {
        my $usage_error = App::perlc::UsageError->caught($@) // die $@;

        App::perlc::CLI->print_usage_error( usage_error => $usage_error, config => 0 );
    }

=head1 DESCRIPTION

perlc throws an App::perlc::UsageError for a mistake the user can fix, and catches only these to show the usage.  Anything else it dies with is a bug, and is rethrown.

Its message is bare, with no final newline or period, for the catcher to format.  It stringifies to its message.

=head1 METHODS

=over 4

=item throw( $message )

Dies with a new App::perlc::UsageError holding $message.

=item caught( $error )

Returns $error if it is an App::perlc::UsageError, or undef.

=item message

Returns the message.

=back

=head1 AUTHOR

Miller Hall E<lt>tmhall@cpan.orgE<gt>

=head1 COPYRIGHT AND LICENSE

This software is copyright (c) 2026 by Miller Hall E<lt>tmhall@cpan.orgE<gt>.

This library is free software; you can redistribute it and/or modify it under
the same terms as Perl itself.

See L<https://dev.perl.org/licenses/>

=cut
