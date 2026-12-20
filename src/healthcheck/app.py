import json
import logging
import os
import urllib.error
import urllib.request
import boto3

logger = logging.getLogger()
logger.setLevel(logging.INFO)

URL = os.environ["HEALTH_URL"]
TRIAGE_FUNCTION = os.environ["TRIAGE_FUNCTION"]
# Must match the alarm's name in healthcheck.tf, so both paths share one incident record
ALARM_NAME = "orders-api-healthcheck-failed"
lam = boto3.client("lambda")


def start_triage(reason):
    """Start the triage now, in the same format SNS uses, without waiting for it."""
    message = json.dumps({"AlarmName": ALARM_NAME, "NewStateValue": "ALARM", "NewStateReason": reason})
    try:
        lam.invoke(
            FunctionName=TRIAGE_FUNCTION,
            InvocationType="Event",
            Payload=json.dumps({"Records": [{"Sns": {"Message": message}}]}),
        )
    except Exception:
        logger.exception("Could not start the triage; the alarm will still fire")


def handler(event, context):
    try:
        with urllib.request.urlopen(URL, timeout=5) as response:
            status = response.status
            body = json.loads(response.read())
    except urllib.error.HTTPError as e:
        status = e.code
        body = None

    if status != 200 or not body or body.get("order_id") != "1001":
        logger.error("Health check failed: %s returned %s", URL, status)
        start_triage(f"Health check failed: /orders/1001 returned {status} (sent straight from the health check)")
        raise RuntimeError(f"Health check failed: {URL} returned {status}")

    logger.info("Health check passed: %s returned 200", URL)
    return {"status": status}
