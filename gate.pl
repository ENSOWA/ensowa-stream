use IO::Socket::INET;
use Fcntl qw(:DEFAULT);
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
