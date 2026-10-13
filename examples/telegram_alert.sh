#!/usr/bin/env bash

# Example NoirCon status command that sends an alert to Telegram.
# Set it as PASS_CMD, FAIL_CMD, RECOVERED_CMD or UNKNOWN_CMD in the NoirCon configuration file.
# NoirCon passes the connection settings as one "KEY=value;KEY=value;" argument.

# Replace these with your Telegram bot token and chat ID
BOT_TOKEN="your_bot_token_here"
CHAT_ID="your_chat_id_here"

# Deserialize the incoming settings string into an associative array
declare -A settings
while IFS='=' read -r key value; do
    [[ -n "$key" ]] && settings["$key"]="$value"
done < <(tr ';' '\n' <<<"$1")

SUBJECT="${settings["MESSAGE_TITLE"]:-NoirCon ${settings["STATUS"]}}"
MESSAGE="${settings["MESSAGE"]}"

# Function to send a message to Telegram
send_telegram_message() {
    local subject=$1
    local message=$2

    # --data-urlencode keeps characters such as & and + in the message intact
    curl --silent --show-error --fail --max-time 10 -X POST "https://api.telegram.org/bot${BOT_TOKEN}/sendMessage" \
        --data-urlencode "chat_id=${CHAT_ID}" \
        --data-urlencode "text=${subject}

${message}"
}

# Send the alert message
send_telegram_message "$SUBJECT" "$MESSAGE"
