#!/usr/bin/env perl

use strict;
use warnings;

## no critic (RequireExtendedFormatting) the patterns match literal messages

use Test2::V0;

plan 7;

use FindBin qw($Bin);
use lib "$Bin/../lib", "$Bin/../../lib";

use Local::NamedArgs;

# Classes built on App::perlc::OO::Object, at the end of this file:
#
#     Local::Shelf    label (required), books (writable, a list by default),
#                     width (default 80), summary (a default from label), note
#     Local::Even     number, checked by a new of its own

subtest 'new(...)' => sub {
    plan 3;

    my $shelf = Local::Shelf->new( label => 'Perl', width => 0, note => undef );

    is( $shelf->label, 'Perl', 'sets the fields given' );
    is( $shelf->width, 0,      'a false value given is kept over the default' );
    is( $shelf->note,  undef,  'a field given undef is undef' );
};

subtest 'new([invalid args])' => sub {
    my @cases = (
        {   test_name        => 'an argument that is not a field',
            args             => [ label => 'Perl', lable => 'Perl', colour => 'red' ],
            expected_message => 'Unrecognized parameters: colour lable',
        },
        {   test_name        => 'no required field',
            args             => [ width => 80 ],
            expected_message => 'label is required',
        },
    );

    plan scalar @cases;

    for my $case (@cases) {
        my $args             = Local::NamedArgs->new(%$case);
        my $test_name        = $args->get_r('test_name');
        my $new_args         = $args->get_r('args');
        my $expected_message = $args->get_r('expected_message');

        $args->done;

        my ($message) = split /\n/, dies { Local::Shelf->new(@$new_args) };

        like( $message, qr/\A\Q$expected_message\E at /, $test_name );
    }
};

subtest 'defaults' => sub {
    plan 6;

    my $shelf = Local::Shelf->new( label => 'Perl' );

    is( $shelf->width, 80,    'a plain value' );
    is( $shelf->note,  undef, 'undef without one' );

    # Not yet read, so not yet worked out from the label
    $shelf->label('Ruby');
    is( $shelf->summary, 'Shelf of Ruby', 'a sub is given the object, when the field is first read' );

    $shelf->label('Python');
    is( $shelf->summary, 'Shelf of Ruby', 'and only then' );

    push @{ $shelf->books }, 'Camel';
    is( $shelf->books,                                ['Camel'], 'a list is kept once read' );
    is( Local::Shelf->new( label => 'Other' )->books, [],        'and is not shared with another object' );
};

subtest 'accessors' => sub {
    plan 3;

    my $shelf = Local::Shelf->new( label => 'Perl' );

    is( $shelf->books( ['Llama'] ), ['Llama'], 'a writable one sets the field and returns it' );

    my ($message) = split /\n/, dies { $shelf->width(100) };

    like( $message, qr/\Awidth is read-only at /, 'a read-only one given a value dies' );
    is( $shelf->width, 80, 'and leaves the field as it was' );
};

subtest 'a new that calls SUPER::new' => sub {
    plan 2;

    is( Local::Even->new( number => 4 )->number, 4, 'returns the object built' );

    my ($message) = split /\n/, dies { Local::Even->new( number => 3 ) };

    like( $message, qr/\A3 is not even at /, 'can check it' );
};

subtest 'meta' => sub {
    plan 6;

    my $meta = Local::Shelf->meta;

    is( $meta->name,                        'Local::Shelf',                       'names its class' );
    is( [ map { $_->name } $meta->fields ], [qw(label books width summary note)], 'fields are in the order declared' );
    is( [ map { $_->name } Local::Even->meta->fields ], ['number'],               'each class has its own' );
    is( $meta->field_by_name('width')->name,            'width',                  'field_by_name finds one' );
    is( $meta->field_by_name('widt'),                   undef,                    'or none' );
    ref_is( Local::Shelf->new( label => 'Perl' )->meta, $meta, 'an object has the meta of its class' );
};

subtest 'a field and its value on an object' => sub {
    plan 9;

    my $shelf = Local::Shelf->new( label => 'Perl' );
    my $label = $shelf->meta->field_by_name('label');
    my $width = $shelf->meta->field_by_name('width');

    ok( $label->is_required,  'required' );
    ok( !$width->is_required, 'not required' );
    ok( $label->is_writable,  'writable' );
    ok( !$width->is_writable, 'not writable' );

    ok( !$width->has_value($shelf), 'has no value before its default is read' );
    is( $width->get_value($shelf), 80, 'get_value fills in the default' );
    ok( $width->has_value($shelf), 'which is then its value' );

    $width->set_value( $shelf, 100 );
    is( $shelf->width, 100, 'set_value sets a read-only field' );

    $width->clear_value($shelf);
    is( $shelf->width, 80, 'clear_value brings back the default' );
};

# In BEGIN, as the subtests above run before the end of the file
BEGIN {

    package Local::Shelf;

    use parent 'App::perlc::OO::Object';

    __PACKAGE__->has( label   => ( required => 1, writable => 1 ) );
    __PACKAGE__->has( books   => ( writable => 1, default  => sub { [] } ) );
    __PACKAGE__->has( width   => ( default  => 80 ) );
    __PACKAGE__->has( summary => ( default  => sub { 'Shelf of ' . $_[0]->label } ) );
    __PACKAGE__->has( note    => () );
}

BEGIN {

    package Local::Even;    ## no critic (ProhibitMultiplePackages) test class, beside the other

    use Carp qw(confess);

    use parent 'App::perlc::OO::Object';

    __PACKAGE__->has( number => ( required => 1 ) );

    sub new {
        my ( $class, %args ) = @_;

        my $self = $class->SUPER::new(%args);

        confess "@{[ $self->number ]} is not even" if $self->number % 2;

        return $self;
    }
}
