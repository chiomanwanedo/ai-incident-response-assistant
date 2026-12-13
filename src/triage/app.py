import json
import logging
import os
import re
import time
import urllib.request

import boto3

logger = logging.getLogger()
logger.setLevel(logging.INFO)

logs = boto3.client("logs")
ssm = boto3.client("ssm")

APP_LOG_GROUP = os.environ["APP_LOG_GROUP"]
SLACK_PARAM = os.environ["SLACK_PARAM"]
WINDOW_MINUTES = int(os.environ.get("WINDOW_MINUTES", "10"))
MAX_LINES = 5


def handler(event, context):
    for record in event.get("Records", []):
        alarm = json.loads(record["Sns"]["Message"])
        handle_alarm(alarm)


def handle_alarm(alarm):
    name = alarm.get("AlarmName", "unknown alarm")
    state = alarm.get("NewStateValue", "UNKNOWN")
    reason = alarm.get("NewStateReason", "")

    if state != "ALARM":
        post_to_slack(f":white_check_mark: *{name}* is back to *{state}*.")
        return

    try:
        errors = recent_errors()
    except Exception as e:
        logger.exception("Could not read logs")
        errors = [f"(could not read logs: {type(e).__name__})"]

    lines = "\n".join(f"• `{line}`" for line in errors) or "• No errors found in the logs for this window."
    post_to_slack(
        f":rotating_light: *{name}* is in *ALARM*\n"
        f"*Why it fired:* {reason}\n"
        f"*Recent errors in {APP_LOG_GROUP} (last {WINDOW_MINUTES} min):*\n{lines}"
    )


def recent_errors():
    end = int(time.time() * 1000)
    start = end - WINDOW_MINUTES * 60 * 1000
    response = logs.filter_log_events(
        logGroupName=APP_LOG_GROUP,
        startTime=start,
        endTime=end,
        filterPattern="?ERROR ?Exception",
        limit=50,
    )
    found = []
    for event in response.get("events", []):
        # A traceback is one log event; its last line names the actual error.
        last_line = event["message"].strip().splitlines()[-1]
        last_line = re.sub(r"\b\d{12}\b", "<account-id>", last_line)[:300]
        if last_line not in found:
            found.append(last_line)
    return found[-MAX_LINES:]


def post_to_slack(text):
    url = ssm.get_parameter(Name=SLACK_PARAM, WithDecryption=True)["Parameter"]["Value"]
    body = json.dumps({"text": text}).encode()
    request = urllib.request.Request(url, data=body, headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(request, timeout=5) as response:
        logger.info("Posted to Slack: HTTP %s", response.status)
