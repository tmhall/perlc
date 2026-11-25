package Local::CodeAudit;

use strict;
use warnings;

BEGIN {
    our @EXPORT_OK = qw(
        audit_lines
        manifest_files
    );
}

use Exporter qw(import);
use Carp qw(confess);
use List::Util qw(any);
use Path::Tiny qw(path);
use Test2::V0;

# Framework for tests under xt/code_audit/, checking the distribution's
# source, not what perlc does.  Load with:
#
#     use FindBin qw($Bin);
#     use lib "$Bin/../lib";
#     use Local::CodeAudit qw(audit_lines);
#
# Files from the MANIFEST, not git, so audits check what the distribution ships.

my $ROOT = path(__FILE__)->parent(4)->realpath;

# MANIFEST files, relative to the distribution root, matching $pattern
#
#     my @modules = manifest_files(qr{\Alib/.+\.pm\z});
sub manifest_files {
    my ($pattern) = @_;

    my @manifest = map { m{\A(\S+)} ? $1 : () } $ROOT->child('MANIFEST')->lines_utf8( { chomp => 1 } );

    my @manifest_files = grep { $_ =~ $pattern } @manifest;

    return @manifest_files;
}

# Subtest name: each code line of MANIFEST files matching files against rules'
# patterns.  One assertion per file, failing with the line number and rule name
# of every match.
#
# Only code: not full-line comments, POD, or after __END__ or __DATA__; a
# trailing comment is checked with its code.  The test file running the audit
# isn't checked, as its patterns name what they look for.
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
# A marker naming the audit excuses a line, as with ## no critic, best followed
# by the reason:
#
#     use Data::Dumper;    ## no code_audit (debugging) dumps the parse for --verbose
#
# Audit's name: the running test's file name without .t, unless marker given.
# A marker excusing no match fails, so none outlives its code.
sub audit_lines {
    my (%args) = @_;

    my $self = path($0)->realpath->relative($ROOT);

    my $name          = delete $args{name}   // confess 'name is required';
    my $files_pattern = delete $args{files}  // confess 'files is required';
    my $rules         = delete $args{rules}  // confess 'rules is required';
    my $marker        = delete $args{marker} // $self->basename(qr/\.t\z/);

    confess "Unrecognized parameters: @{[ keys %args ]}" if keys %args;

    my @files = grep { $_ ne $self->stringify } manifest_files($files_pattern);

    return subtest $name => sub {
        plan 1 + @files;

        # None: the pattern or MANIFEST parse went wrong, else passes checking nothing
        ok( scalar @files, 'the MANIFEST lists files to check' );

        for my $file (@files) {
            my @found;

            for my $code_line ( code_lines($file) ) {
                my ( $line_number, $line ) = @$code_line;

                my @matched = grep { $line =~ $_->{pattern} } @$rules;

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

# True if $line has a ## no code_audit marker naming $marker, among any others
# in its parentheses
sub is_excused {
    my ( $line, $marker ) = @_;

    my ($names) = $line =~ /\#\#\s*no\s+code_audit\s*\(([^)]*)\)/x;

    my $is_excused = defined $names && any { $_ eq $marker } split /[\s,]+/, $names;

    return $is_excused;
}

# Code lines in $file, each [ line number, line ]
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
