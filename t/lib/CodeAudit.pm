package CodeAudit;

use strict;
use warnings;

BEGIN {
    our @EXPORT_OK = qw(
        audit_lines
        manifest_files
    );
}

use Exporter qw(import);
use List::Util qw(any);
use Path::Tiny qw(path);
use Test2::V0;

# A framework for the tests under t/code_audit/, which check the source of the
# distribution rather than what perlc does.  Load with:
#
#     use FindBin qw($Bin);
#     use lib "$Bin/../lib";
#     use CodeAudit qw(audit_lines);
#
# The files are those in the MANIFEST rather than from git, so that an audit
# runs from the CPAN tarball too.

my $ROOT = path(__FILE__)->parent(3)->realpath;

# The files in the MANIFEST, relative to the root of the distribution, that
# match $pattern
#
#     my @modules = manifest_files(qr{\Alib/.+\.pm\z});
sub manifest_files {
    my ($pattern) = @_;

    my @manifest = map { m{\A(\S+)} ? $1 : () } $ROOT->child('MANIFEST')->lines_utf8( { chomp => 1 } );

    return grep { $_ =~ $pattern } @manifest;
}

# A subtest, named $args{name}, checking each line of code in the MANIFEST
# files matching $args{files} against the patterns of $args{rules}.  Each
# file is an assertion of its own, which fails listing the line number and
# rule name of every match.
#
# Only code is checked: not full-line comments, POD, or what follows __END__
# or __DATA__.  A comment after code on the same line is checked with it.
# The test file running the audit is not checked, as its patterns name what
# they look for.
#
#     plan 1;
#
#     audit_lines(
#         name  => 'no debugging left in',
#         files => qr{\A(?:lib|bin)/},
#         rules => [
#             { name => 'Data::Dumper', pattern => qr/\bData::Dumper\b/ },
#             { name => 'Carp::Always', pattern => qr/\bCarp::Always\b/ },
#         ],
#     );
#
# A line is excused by a marker naming the audit, as with ## no critic, and
# best followed by the reason:
#
#     use Data::Dumper;    ## no code_audit (debugging) dumps the parse for --verbose
#
# The audit's name is the file name of the test running it, without the .t,
# unless given as $args{marker}.  A marker that excuses no match fails, so
# that none outlives the code it was for.
sub audit_lines {
    my (%args) = @_;

    my $self   = path($0)->realpath->relative($ROOT);
    my $marker = $args{marker} // $self->basename(qr/\.t\z/);
    my @files  = grep { $_ ne $self->stringify } manifest_files( $args{files} );

    return subtest $args{name} => sub {
        plan 1 + @files;

        # None would mean the pattern or the parse of the MANIFEST has gone
        # wrong, and would otherwise pass with nothing checked
        ok( scalar @files, 'the MANIFEST lists files to check' );

        for my $file (@files) {
            my @found;

            for my $code_line ( code_lines($file) ) {
                my ( $line_number, $line ) = @$code_line;

                my @matched = grep { $line =~ $_->{pattern} } @{ $args{rules} };

                if ( is_excused( $line, $marker ) ) {
                    push @found, "line $line_number: ## no code_audit ($marker) excuses nothing" if !@matched;
                    next;
                }

                push @found, map {"line $line_number: $_->{name}"} @matched;
            }

            ok( !@found, $file ) or diag join "\n", @found;
        }
    };
}

# True when $line has a ## no code_audit marker naming $marker, among any
# others in its parentheses
sub is_excused {
    my ( $line, $marker ) = @_;

    my ($names) = $line =~ /\#\#\s*no\s+code_audit\s*\(([^)]*)\)/x or return 0;

    return any { $_ eq $marker } split /[\s,]+/, $names;
}

# The lines of code in $file, each as [ line number, line ]
sub code_lines {
    my ($file) = @_;

    my @lines;
    my $line_number = 0;
    my $in_pod;

    for my $line ( $ROOT->child($file)->lines_utf8 ) {
        $line_number++;

        last if $line =~ /^__(?:END|DATA)__\b/;

        if ( $line =~ /^=(\w+)/ ) {
            $in_pod = $1 ne 'cut';
            next;
        }

        next if $in_pod || $line =~ /^\s*#/;

        push @lines, [ $line_number, $line ];
    }

    return @lines;
}

1;
