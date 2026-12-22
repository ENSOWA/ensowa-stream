use strict;
use warnings;
use Fcntl qw(:DEFAULT :flock);
use POSIX qw(strftime);
use IO::Handle;
# The minimal image has perl-base. Linux provides a monotonic clock in seconds.
sub uptime {
    open my $in, '<', '/proc/uptime' or die;
    return (split / /, scalar <$in>)[0];
}

umask 0077;
delete $ENV{FFREPORT};
my $mode = shift // 'check';
my $dest = shift // 'relay';
my @custom = map { "custom$_" } 1..4;
my @targets = (qw(youtube telegram twitch), @custom);
my $events = '/tmp/stream.events';

# Only internal enums and numeric counters reach the bounded event file.
sub event {
    my ($name, $state, $seconds) = @_;
    # The admission gate emits these transitions before acknowledging OBS.
    if ($name eq 'relay' && $state eq 'accepted') {
        unlink map { "/tmp/$_.progress" } @targets;
        unlink '/tmp/session.end';
        if (open my $start, '>', '/tmp/session.start') { print $start int(uptime()) }
    } elsif ($name eq 'relay' && $state eq 'ended' && !-e '/tmp/stream.owner') {
        if (open my $end, '>', '/tmp/session.end') { print $end int(uptime()) }
    }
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
        print if /\A[0-9T:Z-]{20} (relay|youtube|telegram|twitch|custom[1-4]) (starting|accepted|denied|ended|worker|failed|stopped|invalid) seconds=\d+\n\z/;
    }
    exit 0;
}
# Read only local numeric progress, never the key file or process arguments.
sub dashboard {
    my ($now, $publishing) = (time, -e '/tmp/stream.owner');
    my $seconds = 0;
    if (open my $start, '<', '/tmp/session.start') {
        my $since = <$start> // 0;
        my $until = int(uptime());
        if (!$publishing && open my $end, '<', '/tmp/session.end') { $until = <$end> // $until }
        $seconds = $until - $since if $until >= $since;
    }
    printf "Session %s %d\n", $publishing ? 'live' : 'idle', $seconds;
    print "Destination  State       Mbps AvgMbps Retries\n";
    for my $name (@targets) {
        next unless ($ENV{uc($name).'_ENABLED'} // '') eq '1';
        my ($state,$rate) = ($publishing ? 'waiting' : 'idle', '-');
        my ($avg,$tries) = ("-",0);
        if (open my $in, '<', "/tmp/$name.progress") {
            my $row = <$in> // '';
            if ($row =~ /\A(\d+) (\d+) (\d+(?:\.\d+)?) (\d+\.\d+) (\d+)\n\z/) {
                my ($pid,$stamp,$mbps) = ($1,$2,$3);
                ($avg,$tries) = (sprintf("%.2f",$4),$5);
                if ($pid > 1 && kill(0,$pid)) {
                    if (!$publishing) { $state = 'stopping' }
                    elsif ($now - $stamp > 5) { $state = 'stalled' }
                    elsif ($mbps > 0) { ($state,$rate) = ('sending',sprintf('%.2f',$mbps)) }
                    else { $state = 'starting' }
                }
            }
        }
        printf "%-12s %-10s %s %s %d\n", $name,$state,$rate,$avg,$tries;
    }
}
if ($mode eq 'dashboard') { dashboard(); exit 0 }

my $retries = 0;
sub progress {
    my ($stamp,$rate,$average) = @_;
    my $path = "/tmp/$dest.progress";
    open my $out, '>', "$path.$$" or return;
    printf $out "%d %d %.4f %.4f %d\n", $$,$stamp,$rate,$average,$retries;
    close $out and rename "$path.$$", $path;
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
        invalid() unless $line =~ /\A(YOUTUBE|TELEGRAM|TWITCH|CUSTOM[1-4])_KEY=([\x21-\x7e]*)\z/;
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
# Extra outputs require an explicit enable flag and a dedicated key.
# Permit DNS hosts on the normal TLS port and a single application segment.
for my $name (@custom) {
    $ENV{uc($name).'_ENABLED'} //= '0';
    $allowed{$name} = qr{(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}(?::443)?/[A-Za-z0-9_-]{1,64}/};
}
trust();
my %keys = read_keys();
my %url;
for my $name (@targets) {
    my $flag = $ENV{uc($name).'_ENABLED'} // '';
    invalid() unless $flag =~ /\A[01]\z/;
    next unless $flag;
    my $server = $ENV{uc($name).'_URL'} // '';
    invalid() if $server =~ /\.invalid(?::443)?\//;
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
    pipe(my $reader, my $writer) or invalid();
    $reader->blocking(0);
    my ($last,$bytes,$pending) = (uptime(),0,'');
    my $origin = $last;
    if (open my $prev, '<', "/tmp/$dest.progress") {
        my $row = <$prev> // '';
        $retries = $1 + 1 if $row =~ / (\d+)\n\z/;
    }
    progress(time,0,0);
    my ($child, $stopping);
    $SIG{TERM} = sub { $stopping=1; kill 'TERM', $child if $child };
    event($dest, 'worker', 0);
    $child = fork();
    invalid() unless defined $child;
    if (!$child) {
        $SIG{TERM} = 'DEFAULT';
        close $reader;
        open STDOUT, '>&', $writer or exit 126;
        close $writer;
        exec '/usr/bin/ffmpeg', qw(-progress pipe:1 -nostats -nostdin -hide_banner -loglevel quiet),
            '-i', 'rtmp://127.0.0.1:1935/live/master',
            qw(-map 0:v:0 -map 0:a:0 -c copy -f flv),
            '-protocol_whitelist', 'rtmps,tls,tcp', '-tls_verify', '1',
            '-verifyhost', $host, '-ca_file', '/run/ca.pem',
            '-fpre', '/proc/self/fd/'.fileno($fh), $url{$dest};
        exit 127;
    }
    close $writer;
    close $fh;
    kill 'TERM', $child if $stopping;
    # Poll so deferred Perl signals can interrupt a blocked RTMP reader.
    my $ticks = 0;
    while (1) {
        my $result = waitpid($child, POSIX::WNOHANG());
        last if $result == $child;
        if ($result < 0) { next if $!{EINTR}; invalid() }
        if ($stopping && ++$ticks == 20) { kill 'KILL', $child }
        if (!$stopping) {
            # Drain the nonblocking FFmpeg progress pipe. Keep only total_size.
            my $chunk;
            while (sysread($reader, $chunk, 4096)) {
                $pending .= $chunk;
                while ($pending =~ s/\A([^\n]*)\n//) {
                    my $line = $1;
                    next unless $line =~ /\Atotal_size=(\d+)\z/;
                    my $size = $1;
                    next if $size <= $bytes;
                    my $now = uptime();
                    my $elapsed = $now - $last;
                    next if $elapsed < 0.8;
                    progress(time, ($size - $bytes) * 8 / $elapsed / 1_000_000,
                        $size * 8 / ($now - $origin) / 1_000_000);
                    ($last,$bytes) = ($now,$size);
                }
                $pending = '' if length($pending) > 8192;
            }
        }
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
