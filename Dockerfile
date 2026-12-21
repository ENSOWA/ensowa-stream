FROM debian:13-slim
RUN apt-get update \
 && apt-get install -y --no-install-recommends nginx libnginx-mod-rtmp ffmpeg perl \
 && rm -rf /var/lib/apt/lists/*
COPY relay.pl gate.pl nginx.conf /
USER 33:33
STOPSIGNAL SIGQUIT
ENTRYPOINT ["/usr/bin/perl", "/relay.pl"]
CMD ["check"]
