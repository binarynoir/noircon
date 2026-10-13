FROM alpine:3.20

# Install the runtime dependencies
RUN apk add --no-cache bash coreutils curl jq tini iputils-ping netcat-openbsd openssl whois

# Run as an unprivileged user
RUN adduser -D -h /app noir

# Install the script and man page from this checkout
COPY --chmod=755 noircon /usr/local/bin/noircon
COPY noircon.1 /usr/share/man/man1/noircon.1

USER noir
WORKDIR /app

# Create the default configuration. Mount your own file over /app/noircon.json to replace it.
RUN noircon --init -c /app/noircon.json -C /app/cache

# Run in the foreground so logs reach `docker logs` and `docker stop` reaches the app.
# Arguments given to `docker run` are added after the configuration file option.
ENTRYPOINT ["/sbin/tini", "--", "noircon", "-c", "/app/noircon.json"]
