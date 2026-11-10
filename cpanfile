requires 'perl', '5.014';

requires 'CPAN::Meta::YAML';
requires 'Data::Dump';
requires 'Getopt::Long', '2.39';
requires 'Getopt::Long::Descriptive';
requires 'JSON::PP';
requires 'List::Util', '1.33';
requires 'Moose';
requires 'MooseX::Getopt';
requires 'MooseX::Singleton';
requires 'namespace::autoclean';
requires 'Path::Tiny';
requires 'Pod::Usage';

on 'test' => sub {
    requires 'Capture::Tiny';
    requires 'Test2::V0';
    requires 'Test::TempDir::Tiny';
};
