use strict;
use warnings;

use 5.014;

use ExtUtils::MakeMaker;

# Dependencies are kept in step with the cpanfile, which CI installs from
WriteMakefile(
    NAME             => 'App::perlc',
    VERSION_FROM     => 'lib/App/perlc.pm',
    ABSTRACT_FROM    => 'lib/App/perlc.pm',
    AUTHOR           => 'Miller Hall <tmhall@cpan.org>',
    LICENSE          => 'perl_5',
    MIN_PERL_VERSION => '5.014',
    EXE_FILES        => ['bin/perlc'],

    CONFIGURE_REQUIRES => {
        'ExtUtils::MakeMaker' => '6.64',
    },
    PREREQ_PM => {
        'CPAN::Meta::YAML'          => 0,
        'Data::Dump'                => 0,
        'Getopt::Long'              => '2.39',
        'Getopt::Long::Descriptive' => 0,
        'JSON::PP'                  => 0,
        'List::Util'                => '1.33',
        'Moose'                     => 0,
        'MooseX::Getopt'            => 0,
        'MooseX::Singleton'         => 0,
        'namespace::autoclean'      => 0,
        'Path::Tiny'                => 0,
        'Pod::Usage'                => 0,
    },
    TEST_REQUIRES => {
        'Capture::Tiny'       => 0,
        'Test2::V0'           => 0,
        'Test::TempDir::Tiny' => 0,
    },

    # The tests are grouped into unit, component and e2e directories, after the
    # report of the environment they run in
    test => { TESTS => 't/*.t t/*/*.t' },

    META_MERGE => {
        'meta-spec' => { version => 2 },
        resources   => {
            repository => {
                type => 'git',
                url  => 'https://github.com/tmhall/perlc.git',
                web  => 'https://github.com/tmhall/perlc',
            },
            bugtracker => { web => 'https://github.com/tmhall/perlc/issues' },
        },
        no_index => { directory => ['t/lib'] },
    },
);

# The lib/.perlcrc configures perlc for this repository, but installed it would
# mark the directory of the installed modules as a repository, so it is left
# out of the files installed from lib
package MY;

sub libscan {
    my ( $self, $path ) = @_;

    return '' if $path =~ m{(?:\A|/)\.perlcrc\z};

    return $self->SUPER::libscan($path);
}
