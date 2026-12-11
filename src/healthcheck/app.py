import json
import logging
import os
import urllib.error
import urllib.request

logger = logging.getLogger()
logger.setLevel(logging.INFO)

URL = os.environ["HEALTH_URL"]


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
        raise RuntimeError(f"Health check failed: {URL} returned {status}")

    logger.info("Health check passed: %s returned 200", URL)
    return {"status": status}
