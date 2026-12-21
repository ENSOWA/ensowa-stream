use strict;
use warnings;
use Fcntl qw(:DEFAULT :flock);
use POSIX qw(strftime);
use IO::Handle;

umask 0077;
delete $ENV{FFREPORT};
my $mode = shift // 'check';
my $dest = shift // 'relay';
my @targets = qw(youtube telegram twitch);
my $events = '/tmp/stream.events';

# Only internal enums and numeric counters reach the bounded event file.
sub event {
    my ($name, $state, $seconds) = @_;
    sysopen(my $fh, $events, O_RDWR|O_CREAT, 0600) or return;
    flock($fh, LOCK_EX) or return;
    my @rows = <$fh>;
    shift @rows while @rows >= 100;
    seek($fh, 0, 0) or return;
    truncate($fh, 0) or return;
    print $fh @rows, strftime('%Y-%m-%dT%H:%M:%SZ', gmtime),
        " $name $state seconds=$seconds\n";
    close $fh;
}

if ($mode eq 'logs') {
    open my $log, '<', $events or exit 0;
    flock($log, LOCK_SH) or exit 2;
    while (<$log>) {
        print if /\A[0-9T:Z-]{20} (relay|youtube|telegram|twitch) (starting|accepted|denied|ended|worker|failed|stopped|invalid) seconds=\d+\n\z/;
    }
    exit 0;
}
open STDERR, '>', '/dev/null' or exit 2;
open STDOUT, '>', '/dev/null' or exit 2;
if ($mode eq 'gate') { do '/gate.pl'; exit 3 }
exit 4 unless $mode =~ /\A(?:check|start|worker)\z/;
exit 4 unless $mode eq 'worker' ? (grep { $_ eq $dest } @targets) : $dest eq 'relay';

sub invalid { event($dest, 'invalid', 0); exit 10 }

sub read_keys {
    open my $in, '<:raw', '/run/keys' or invalid();
    my $n = read($in, my $body, 4097);
    invalid() unless $n && $n <= 4096 && eof($in);
    $body =~ s/\r\n/\n/g;
    $body =~ s/\n\z//;
    my %keys;
    for my $line (split /\n/, $body, -1) {
        invalid() unless $line =~ /\A(YOUTUBE|TELEGRAM|TWITCH)_KEY=([\x21-\x7e]*)\z/;
        my ($id, $value) = (lc($1), $2);
        invalid() if exists $keys{$id};
        $value =~ s/\A(["'])(.*)\1\z/$2/;
        invalid() if $value =~ /["']/ || length("rtmp_playpath=$value\n") > 1024;
        $keys{$id} = $value;
    }
    return %keys;
}

sub trust {
    my $pin = $ENV{CA_SHA256} // '';
    invalid() unless $pin =~ /\A[a-f0-9]{64}\z/;
    open my $hash, '-|', '/usr/bin/sha256sum', '/run/ca.pem' or invalid();
    my $line = <$hash>;
    close $hash or invalid();
    invalid() unless $line =~ /^\Q$pin\E  /;
    open my $ca, '<', '/run/ca.pem' or invalid();
    my ($inside, $count, $size) = (0,0,0);
    while (<$ca>) {
        if (/^-----BEGIN CERTIFICATE-----$/) { invalid() if $inside; $inside=1; $size=0 }
        elsif (/^-----END CERTIFICATE-----$/) {
            invalid() unless $inside && $size >= 256;
            $inside=0; $count++;
        } elsif ($inside) { invalid() unless m{^[A-Za-z0-9+/]+=*$}; $size+=length }
        elsif (/^-----/) { invalid() }
    }
    invalid() if $inside || !$count;
}

my %allowed = (
    youtube => qr{[ab]\.rtmps\.youtube\.com(?::443)?/live2/},
    telegram => qr{[a-z0-9-]+\.rtmp\.t\.me(?::443)?/s/},
    twitch => qr{ingest\.global-contribute\.live-video\.net(?::443)?/app/},
);
trust();
my %keys = read_keys();
my %url;
for my $name (@targets) {
    my $flag = $ENV{uc($name).'_ENABLED'} // '';
    invalid() unless $flag =~ /\A[01]\z/;
    next unless $flag;
    my $server = $ENV{uc($name).'_URL'} // '';
    invalid() unless $server =~ m{\Artmps://$allowed{$name}\z} && length($keys{$name} // '');
    $url{$name} = $server;
}
invalid() unless keys %url;
sub preset {
    my ($value) = @_;
    my $path = "/tmp/preset.$$";
    sysopen(my $fh, $path, O_CREAT|O_EXCL|O_RDWR, 0600) or invalid();
    unlink $path or invalid();
    print $fh "rtmp_playpath=$value\n" or invalid();
    $fh->flush or invalid();
    seek($fh, 0, 0) or invalid();
    fcntl($fh, Fcntl::F_SETFD(), 0) or invalid();
    return $fh;
}

if ($mode eq 'worker') {
    invalid() unless exists $url{$dest};
    my $fh = preset($keys{$dest});
    undef %keys;
    my ($host) = $url{$dest} =~ m{^rtmps://([^:/]+)};
    my $started = time;
    my ($child, $stopping);
    $SIG{TERM} = sub { $stopping=1; kill 'TERM', $child if $child };
    event($dest, 'worker', 0);
    $child = fork();
    invalid() unless defined $child;
    if (!$child) {
        $SIG{TERM} = 'DEFAULT';
        exec '/usr/bin/ffmpeg', qw(-nostdin -hide_banner -loglevel quiet),
            '-i', 'rtmp://127.0.0.1:1935/live/master',
            qw(-map 0:v:0 -map 0:a:0 -c copy -f flv),
            '-protocol_whitelist', 'rtmps,tls,tcp', '-tls_verify', '1',
            '-verifyhost', $host, '-ca_file', '/run/ca.pem',
            '-fpre', '/proc/self/fd/'.fileno($fh), $url{$dest};
        exit 127;
    }
    close $fh;
    kill 'TERM', $child if $stopping;
    # Poll so deferred Perl signals can interrupt a blocked RTMP reader.
    my $ticks = 0;
    while (1) {
        my $result = waitpid($child, POSIX::WNOHANG());
        last if $result == $child;
        if ($result < 0) { next if $!{EINTR}; invalid() }
        if ($stopping && ++$ticks == 20) { kill 'KILL', $child }
        select undef, undef, undef, 0.1;
    }
    my $failed = !$stopping && $? != 0;
    event($dest, $failed ? 'failed' : 'stopped', time - $started);
    exit($failed ? 1 : 0);
}

for my $name (sort keys %url) {
    my $fh = preset($keys{$name});
    close $fh;
}
undef %keys;
my $push = join "\n", map {
    "            exec_push /usr/bin/perl /relay.pl worker $_ 2>/dev/null;"
} sort keys %url;
open my $in, '<', '/nginx.conf' or invalid();
open my $out, '>', '/tmp/relay.conf' or invalid();
for my $var ('CA_SHA256', map { (uc($_).'_URL', uc($_).'_ENABLED') } @targets) {
    print $out "env $var;\n";
}
while (<$in>) {
    s/^ +# WORKERS$/$push/;
    print $out $_;
}
close $out or invalid();
my @nginx = ('/usr/sbin/nginx', '-e', '/dev/null', '-c', '/tmp/relay.conf');
system(@nginx, '-t') == 0 or invalid();
exit 0 if $mode eq 'check';
event('relay', 'starting', 0);
exec @nginx, '-g', 'daemon off;';
exit 127;
