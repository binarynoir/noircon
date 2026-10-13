#!/usr/bin/env bash

# Test suite for NoirCon
# Runs offline against local HTTP and TLS servers and a stub whois command.
# Requires bash 4.3+, python3, openssl and the NoirCon dependencies.
# Usage: ./test/test.sh

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP="$SCRIPT_DIR/../noircon"
WORK_DIR="$(mktemp -d)"
CONFIG="$WORK_DIR/config.json"
CACHE="$WORK_DIR/cache"
SITE_DIR="$WORK_DIR/site"
PASSED=0
FAILED=0
SERVER_PIDS=()

# Function: Remove test artifacts and stop the servers
cleanup() {
    "$APP" -c "$CONFIG" --stop >/dev/null 2>&1
    local pid
    for pid in "${SERVER_PIDS[@]}"; do
        kill "$pid" 2>/dev/null
    done
    rm -rf "$WORK_DIR"
}
trap cleanup EXIT

# Function: Run the app and capture its output and exit code
run() {
    OUTPUT=$("$APP" "$@" 2>&1 </dev/null)
    STATUS=$?
}

# Function: Record a passing or failing assertion
check() {
    local description="$1"
    shift
    if "$@"; then
        PASSED=$((PASSED + 1))
        printf "  ok   %s\n" "$description"
    else
        FAILED=$((FAILED + 1))
        printf "  FAIL %s\n" "$description"
        printf "       exit code: %s\n" "${STATUS:-n/a}"
        printf "%s\n" "${OUTPUT:-}" | sed 's/^/       | /' | head -20
    fi
}

status_is() { [[ "$STATUS" -eq "$1" ]]; }
output_has() { [[ "$OUTPUT" == *"$1"* ]]; }
output_lacks() { [[ "$OUTPUT" != *"$1"* ]]; }
output_matches() { [[ "$OUTPUT" =~ $1 ]]; }
json_true() { jq -e "$1" "$2" >/dev/null; }

# Function: Get the last recorded status for a connection
last_status() {
    tail -n 1 "$CACHE/default/$1.csv" | cut -d, -f2
}

# Function: Find a free local port
free_port() {
    python3 -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])'
}

# Function: Wait until a local port accepts connections
wait_for_port() {
    for _ in {1..50}; do
        nc -z 127.0.0.1 "$1" 2>/dev/null && return 0
        sleep 0.1
    done
    echo "Server on port $1 did not start" >&2
    exit 1
}

# Function: Write a configuration file with the given connections
write_config() {
    cat >"$CONFIG" <<EOF
{
    "configuration": {
        "CACHE_DIR": "$CACHE",
        "LOG_FILE": "$CACHE/noircon.log",
        "CHECK_INTERVAL": "1s",
        "TIMEOUT": "3s",
        "SYSTEM_NAME": "test system"
    },
    "connections": {
        "default": [ $1 ]
    }
}
EOF
}

# Web server with a page, a directory that redirects, and nothing at /missing
mkdir -p "$SITE_DIR/sub"
echo ok >"$SITE_DIR/index.html"
echo ok >"$SITE_DIR/sub/index.html"
HTTP_PORT=$(free_port)
python3 -m http.server "$HTTP_PORT" --bind 127.0.0.1 --directory "$SITE_DIR" >/dev/null 2>&1 &
SERVER_PIDS+=($!)
wait_for_port "$HTTP_PORT"
CLOSED_PORT=$(free_port)

# TLS server with a certificate that expires in 10 days
openssl req -x509 -newkey rsa:2048 -nodes -subj "/CN=localhost" -days 10 \
    -keyout "$WORK_DIR/key.pem" -out "$WORK_DIR/cert.pem" >/dev/null 2>&1
TLS_PORT=$(free_port)
openssl s_server -quiet -accept "$TLS_PORT" -cert "$WORK_DIR/cert.pem" -key "$WORK_DIR/key.pem" -www >/dev/null 2>&1 &
SERVER_PIDS+=($!)
wait_for_port "$TLS_PORT"

# Stub whois that reports an expiry date taken from an environment variable
mkdir -p "$WORK_DIR/bin"
cat >"$WORK_DIR/bin/whois" <<'EOF'
#!/usr/bin/env bash
printf "Domain Name: EXAMPLE.TEST\r\nRegistry Expiry Date: %s\r\n" "$WHOIS_EXPIRY"
EOF
chmod +x "$WORK_DIR/bin/whois"
export PATH="$WORK_DIR/bin:$PATH"

# The status command records each call so the test can count them
cat >"$WORK_DIR/on_status.sh" <<EOF
#!/usr/bin/env bash
echo "\$1" >>"$WORK_DIR/on_status.calls"
EOF
chmod +x "$WORK_DIR/on_status.sh"

echo "Command line"
run --help
check "--help exits 0" status_is 0
check "--help shows usage" output_has "Usage:"
run --version
check "--version shows the version" output_has "version:"
run --bogus
check "unknown options are rejected" status_is 1
run stray-argument
check "stray arguments are rejected" status_is 1
run -C "$CACHE" --interval 5x -S
check "invalid intervals are rejected" status_is 1

echo "Configuration"
run --init -c "$WORK_DIR/init.json" -C "$CACHE"
check "--init creates a configuration file" status_is 0
check "the generated configuration is valid JSON" json_true '.connections.default | length == 4' "$WORK_DIR/init.json"
run -c "$WORK_DIR/missing.json" -Z
check "a missing --config file is reported" status_is 1

echo "Connection tests"
write_config "
    { \"NAME\": \"Ping\", \"TYPE\": \"PING\", \"HOST\": \"127.0.0.1\", \"PASS_CMD\": \"$WORK_DIR/on_status.sh\" },
    { \"NAME\": \"HTTP\", \"TYPE\": \"HTTP\", \"URL\": \"http://127.0.0.1:$HTTP_PORT/\" },
    { \"NAME\": \"Redirect\", \"TYPE\": \"HTTP\", \"URL\": \"http://127.0.0.1/sub\", \"PORT\": \"$HTTP_PORT\" },
    { \"NAME\": \"Missing\", \"TYPE\": \"HTTP\", \"URL\": \"http://127.0.0.1:$HTTP_PORT/missing\" },
    { \"NAME\": \"TCP Open\", \"TYPE\": \"TCP\", \"HOST\": \"127.0.0.1\", \"PORT\": \"$HTTP_PORT\" },
    { \"NAME\": \"TCP Closed\", \"TYPE\": \"TCP\", \"HOST\": \"127.0.0.1\", \"PORT\": \"$CLOSED_PORT\" },
    { \"NAME\": \"Bad Host\", \"TYPE\": \"PING\", \"HOST\": \"-c 99 127.0.0.1\" },
    { \"NAME\": \"Bad Type\", \"TYPE\": \"NOPE\" }"
run -c "$CONFIG" -N 1
check "a single pass completes" status_is 0
check "ping to localhost passes" test "$(last_status ping)" = PASS
check "HTTP 200 passes" test "$(last_status http)" = PASS
check "HTTP redirects are followed and PORT is applied" test "$(last_status redirect)" = PASS
check "HTTP 404 fails" test "$(last_status missing)" = FAIL
check "an open TCP port passes" test "$(last_status tcp-open)" = PASS
check "a closed TCP port fails" test "$(last_status tcp-closed)" = FAIL
check "hosts that look like options are refused" test "$(last_status bad-host)" = UNKNOWN
check "unknown connection types are reported" output_has "Unknown connection type 'NOPE'"
check "the status command runs for the connection that sets it" test "$(wc -l <"$WORK_DIR/on_status.calls")" -eq 1
check "the status command receives the settings" grep -q "STATUS=PASS" "$WORK_DIR/on_status.calls"

echo "Recovery"
write_config "{ \"NAME\": \"Flaky\", \"TYPE\": \"HTTP\", \"URL\": \"http://127.0.0.1:$HTTP_PORT/flaky.html\" }"
run -c "$CONFIG" -N 1
check "a missing page fails" test "$(last_status flaky)" = FAIL
echo ok >"$SITE_DIR/flaky.html"
run -c "$CONFIG" -N 1
check "the page is reported as recovered" test "$(last_status flaky)" = RECOVERED
run -c "$CONFIG" -N 1
check "the next check passes" test "$(last_status flaky)" = PASS

echo "Expiry checks"
write_config "
    { \"NAME\": \"Cert Soon\", \"TYPE\": \"CERT\", \"DOMAIN\": \"localhost\", \"PORT\": \"$TLS_PORT\", \"EXPIRY_DAYS\": \"30d\" },
    { \"NAME\": \"Cert OK\", \"TYPE\": \"CERT\", \"DOMAIN\": \"localhost\", \"PORT\": \"$TLS_PORT\", \"EXPIRY_DAYS\": \"5\" },
    { \"NAME\": \"Domain\", \"TYPE\": \"DOMAIN\", \"DOMAIN\": \"example.test\", \"EXPIRY_DAYS\": \"30d\", \"CHECK_FREQUENCY\": \"1d\" }"
WHOIS_EXPIRY="2099-01-01T00:00:00Z" run -c "$CONFIG" -N 1
check "a certificate expiring within EXPIRY_DAYS fails" test "$(last_status cert-soon)" = FAIL
check "a certificate valid beyond EXPIRY_DAYS passes" test "$(last_status cert-ok)" = PASS
# The certificate is valid for exactly 10 days, so the whole days left are 9, or 10 within the first second
check "the certificate message shows the days left" output_matches "will expire in (9|10) days"
check "a domain far from expiry passes" test "$(last_status domain)" = PASS
WHOIS_EXPIRY="2000-01-01T00:00:00Z" run -c "$CONFIG" -N 1
check "CHECK_FREQUENCY skips a recent check" test "$(wc -l <"$CACHE/default/domain.csv")" -eq 1
WHOIS_EXPIRY="2000-01-01T00:00:00Z" run -c "$CONFIG" -N 1 --force
check "--force ignores CHECK_FREQUENCY" test "$(last_status domain)" = FAIL

echo "Reports"
run -c "$CONFIG" -Z
check "--list-connections shows each status" output_has "Cert Soon"
run -c "$CONFIG" -H
check "--history shows totals" output_has "Domain | Total Checks: 2"

echo "Service management"
run -c "$CONFIG" --status
check "--status exits 3 when stopped" status_is 3
run -c "$CONFIG" --start
check "--start starts the service" status_is 0
run -c "$CONFIG" --status
check "--status exits 0 when running" status_is 0
run -c "$CONFIG" --stop
check "--stop stops the service" output_has "service stopped"
check "--stop removes the PID file" test ! -f "$CACHE/noircon.pid"

printf "\n%d passed, %d failed\n" "$PASSED" "$FAILED"
[[ "$FAILED" -eq 0 ]]
