use IO::Socket::INET;
use Fcntl qw(:DEFAULT);
use strict;
my $n = read(STDIN, my $data, 1025);
defined($n) && $n && eof(STDIN) && $n <= 1024 or exit 43;
$data =~ s/\r?\n\z//;
$data =~ s/\Artmp_playpath=// or exit 65;
$data =~ s/\A([\x22\x27])(.*)\1\z/$2/;
$data =~ /\A[\x21-\x7e]+\z/ && $data !~ /[\x22\x27]/ or exit 67;
print STDOUT "rtmp_playpath=", $data, "\n" or exit 43;
close STDOUT or exit 43;
        ' < "$preset" >&4 || exit "$?"
        exec 4>&-
        preset=/proc/self/fd/3
        test -s "$preset" || exit 43
    else
        awk 'NR != 1 || !/^rtmp_playpath=[A-Za-z0-9_-]+$/ {exit 1}' "$preset" || exit 41
    fi
    awk 'NR != 1 || !/^rtmps:\/\/[a-z0-9-]+(\.[a-z0-9-]+)+(:443)?\/[A-Za-z0-9_-]+\/$/ {exit 1}' "$file.url" || exit "$url_error"
}
case "$1" in
    gate)
        # One serial callback listener. Keep the lease across listener respawns.
        exec /usr/bin/perl -MIO::Socket::INET -MFcntl=:DEFAULT -e '
use strict;
my $lease = "/tmp/stream.owner";
my $server = IO::Socket::INET->new(
    LocalAddr => "127.0.0.1", LocalPort => 8080,
    Proto => "tcp", Listen => 16, ReuseAddr => 1
) or die;
$SIG{PIPE} = "IGNORE";
while (my $socket = $server->accept) {
    alarm 3;
    my $line = <$socket> // "";
    while (defined(my $header = <$socket>)) { last if $header eq "\r\n" }
    my $status = "403 Forbidden";
    if ($line =~ m{^GET /publish\?(\S+) HTTP/1\.[01]\r\n$}) {
        my %args;
        for (split /&/, $1) {
            my ($key, $value) = split /=/, $_, 2;
            $args{$key} //= $value // "";
        }
        my $id = $args{clientid};
        if ($id =~ /^\d+$/ && $args{name} eq "master") {
            if ($args{call} eq "publish") {
                if (sysopen(my $out, $lease, O_WRONLY|O_CREAT|O_EXCL, 0600)) {
                    print $out "$id\n" or die;
                    close $out or die;
                    $status = "204 No Content";
                }
            } elsif ($args{call} eq "publish_done") {
                if (open(my $in, "<", $lease)) {
                    unlink $lease if <$in> eq "$id\n";
                }
                $status = "204 No Content";
            }
        }
    }
    event("relay", $status =~ /^204/ ? ($line =~ /call=publish_done/ ? "ended" : "accepted") : "denied", 0);
    print $socket "HTTP/1.0 $status\r\nContent-Length: 0\r\nConnection: close\r\n\r\n";
    close $socket;
    alarm 0;
}

1;
