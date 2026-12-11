package OSSP::uuid;
# Pure-Perl fallback for macOS (and anywhere libossp-uuid is missing).
# Implements only the subset Asbru uses: new(), make("v4"), export("str").
use strict;
use warnings;

sub new { my $c = shift; return bless { str => '' }, $c; }

sub make {
    my ($self, $type) = @_;
    my @b;
    if (open(my $fh, '<:raw', '/dev/urandom')) { my $buf; read($fh, $buf, 16); close $fh; @b = unpack('C16', $buf); }
    else { @b = map { int(rand(256)) } 1..16; }
    $b[6] = ($b[6] & 0x0f) | 0x40;   # version 4
    $b[8] = ($b[8] & 0x3f) | 0x80;   # RFC 4122 variant
    $self->{str} = sprintf('%02x%02x%02x%02x-%02x%02x-%02x%02x-%02x%02x-%02x%02x%02x%02x%02x%02x', @b);
    return 1;
}

sub export { return $_[0]->{str}; }

1;
