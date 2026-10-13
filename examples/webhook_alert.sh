#!/usr/bin/env bash

# Example NoirCon status command that sends an alert to a generic webhook.
# Set it as PASS_CMD, FAIL_CMD, RECOVERED_CMD or UNKNOWN_CMD in the NoirCon configuration file.
# NoirCon passes the connection settings as one "KEY=value;KEY=value;" argument.

# Replace this with your webhook webhook URL
WEBHOOK_URL="your_webhook_url_here"

# Deserialize the incoming settings string into an associative array
declare -A settings
while IFS='=' read -r key value; do
    [[ -n "$key" ]] && settings["$key"]="$value"
done < <(tr ';' '\n' <<<"$1")

SUBJECT="${settings["MESSAGE_TITLE"]:-NoirCon ${settings["STATUS"]}}"
MESSAGE="${settings["MESSAGE"]}"

# Function to send a message to a generic webhook
send_webhook_message() {
    local subject=$1
    local message=$2

    # Build the JSON with jq so quotes and newlines in the message are escaped correctly
    jq -n --arg text "**$subject**

$message" '{text: $text}' |
        curl --silent --show-error --fail --max-time 10 -X POST "$WEBHOOK_URL" \
            -H "Content-Type: application/json" --data @-
}

# Send the alert message
send_webhook_message "$SUBJECT" "$MESSAGE"
