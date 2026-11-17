#!/usr/bin/env perl

use strict;
use warnings;

use Test2::V0;

plan 3;

use FindBin qw($Bin);
use lib "$Bin/../lib", "$Bin/../../lib";

use App::perlc::Perlcrc;
use PerlcTest qw(temp_dir);

# Each .perlcrc is loaded from its own directory, so several can be loaded
# side by side

subtest 'two loaded side by side' => sub {
    plan 4;

    my $one = make_dir("default_cli:\n  ignore:\n    - 'One::'\n");
    my $two = make_dir("default_cli:\n  ignore:\n    - 'Two::'\n");

    my $perlcrc_one = App::perlc::Perlcrc->load($one);
    my $perlcrc_two = App::perlc::Perlcrc->load($two);

    is( $perlcrc_one->default_cli->TO_HASH, { ignore => ['One::'] },            'the first has its own defaults' );
    is( $perlcrc_two->default_cli->TO_HASH, { ignore => ['Two::'] },            'and the second its own' );
    is( $perlcrc_one->path->stringify,      $one->child('.perlcrc')->stringify, 'the first is at its own path' );
    is( $perlcrc_two->path->stringify,      $two->child('.perlcrc')->stringify, 'and the second at its own' );
};

subtest 'a directory without a .perlcrc' => sub {
    plan 2;

    my $dir = temp_dir('none');

    my $perlcrc = App::perlc::Perlcrc->load($dir);

    is( $perlcrc->TO_HASH, {}, 'loads with nothing saved' );
    ok( !$perlcrc->path->exists, 'and loading creates no file' );
};

subtest 'save' => sub {
    plan 2;

    my $empty = temp_dir('empty');
    my $other = make_dir("default_cli:\n  ignore:\n    - 'Other::'\n");

    App::perlc::Perlcrc->load($empty)->save;

    is( $empty->child('.perlcrc')->slurp_utf8, App::perlc::Perlcrc->HEADER, 'writes to the directory it was loaded from' );
    is( App::perlc::Perlcrc->load($other)->default_cli->TO_HASH, { ignore => ['Other::'] }, 'and not to another' );
};

# A new directory whose .perlcrc holds $content
sub make_dir {
    my $content = shift;

    my $dir = temp_dir('perlcrc');

    $dir->child('.perlcrc')->spew_utf8($content);

    return $dir;
}
