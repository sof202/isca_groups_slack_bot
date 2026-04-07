#!/bin/bash

# ── Config ────────────────────────────────────────────────────────────────────
source "$HOME/groups_slack/.slack_config"
TS_FILE="$HOME/groups_slack/.slurm_dashboard_ts"

INTERVAL=900 # 15 minutes
SLURM_JOB_SCRIPT="$HOME/groups_slack/groups.sh"
LOG_FILE="$HOME/groups_slack/logs/slurm_cron.log"

# -- SLURM helpers ------------------------------------------------------------

wait_for_job() {
    local job_id="$1"
    
    while true; do
        STATE=$(sacct -j "$job_id" --format=State --noheader | head -1 | tr -d ' ')
        
        case "$STATE" in
            COMPLETED)
                EXIT_CODE=$(sacct -j "$job_id" --format=ExitCode --noheader | head -1 | tr -d ' ' | cut -d: -f1)
                return "$EXIT_CODE"
                ;;
            FAILED|CANCELLED|TIMEOUT|OUT_OF_MEMORY|NODE_FAIL)
                EXIT_CODE=$(sacct -j "$job_id" --format=ExitCode --noheader | head -1 | tr -d ' ' | cut -d: -f1)
                return "$EXIT_CODE"
                ;;
            PENDING|RUNNING|COMPLETING)
                sleep 5
                ;;
            *)
                echo "Unknown state: $STATE" >> "$LOG_FILE"
                sleep 5
                ;;
        esac
    done
}

# ── Slack helpers ─────────────────────────────────────────────────────────────
build_payload() {
    local status="$1"
    local last_job_id="$2"
    local message="$3"
    local ts_line=""

    [ -f "$TS_FILE" ] && ts_line="\"ts\": \"$(cat $TS_FILE)\","

    cat <<EOF
{
  $ts_line
  "channel": "$CHANNEL_ID",
  "text": "Slurm Dashboard",
  "blocks": [
    {
      "type": "header",
      "text": { "type": "plain_text", "text": "ISCA Status Dashboard" }
    },
    {
      "type": "section",
      "text": { "type": "mrkdwn", "text": "This dashboard shows you if ISCA is setting groups properly (if not, you cannot access shared files in a compute node)." }
    },
    {
      "type": "section",
      "fields": [
        { "type": "mrkdwn", "text": "*Status:*\n$status" },
        { "type": "mrkdwn", "text": "*Last job ID:*\n$last_job_id" }
      ]
    },
    {
      "type": "section",
      "text": { "type": "mrkdwn", "text": "*Info:*\n$message" }
    },
    {
      "type": "divider"
    },
    {
      "type": "context",
      "elements": [
        { "type": "mrkdwn", "text": "_Last checked: $(date)_" }
      ]
    }
  ]
}
EOF
}

post_or_update() {
    local payload="$1"

    if [ -f "$TS_FILE" ]; then
        curl -s -X POST \
            -H "Authorization: Bearer $SLACK_TOKEN" \
            -H "Content-type: application/json" \
            --data "$payload" \
            https://slack.com/api/chat.update >> "$LOG_FILE" 2>&1
    else
        RESPONSE=$(curl -s -X POST \
            -H "Authorization: Bearer $SLACK_TOKEN" \
            -H "Content-type: application/json" \
            --data "$payload" \
            https://slack.com/api/chat.postMessage)

        echo "$RESPONSE" >> "$LOG_FILE"
        echo "" >> "$LOG_FILE"
        echo "$RESPONSE" | grep -o '"ts":"[^"]*"' | cut -d'"' -f4 | head -1 > "$TS_FILE"
    fi
}

# ── Main loop ─────────────────────────────────────────────────────────────────
while true; do
    START=$(date +%s)
    echo "[$(date)] Starting run" >> "$LOG_FILE"

    SUBMIT_OUTPUT=$(sbatch "$SLURM_JOB_SCRIPT" 2>&1)
    JOB_ID=$(echo "$SUBMIT_OUTPUT" | grep -o '[0-9]*$')
    NODE=$(getNode "${JOB_ID}")
    sleep 5

    wait_for_job "${JOB_ID}"
    JOB_EXIT_CODE=$?
    MESSAGE=""

    if [ "${JOB_EXIT_CODE}" -eq 0 ]; then
        STATUS="✅ OK"
        MESSAGE="ISCA is setting groups properly"
    elif [ "${JOB_EXIT_CODE}" -eq 1 ]; then
        STATUS="❌ FAILED"
        MESSAGE="ISCA is not setting groups properly"
        echo "[$(date)] Job (ID: ${JOB_ID}, NODE: ${NODE}) failed: ${MESSAGE}" >> "$LOG_FILE"
    else
        STATUS="❌ FAILED"
        MESSAGE="The groups command itself failed (invalid group ids set)"
        echo "[$(date)] Job (ID: ${JOB_ID}, NODE: ${NODE}) failed: ${MESSAGE}" >> "$LOG_FILE"
    fi

    PAYLOAD=$(build_payload "$STATUS" "$JOB_ID" "$MESSAGE")
    post_or_update "$PAYLOAD"

    # Sleep for remainder of interval
    END=$(date +%s)
    ELAPSED=$((END - START))
    SLEEP_FOR=$((INTERVAL - ELAPSED))
    [ $SLEEP_FOR -gt 0 ] && sleep $SLEEP_FOR
done
