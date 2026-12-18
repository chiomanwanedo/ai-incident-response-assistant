import json
import logging
import os

import boto3

logger = logging.getLogger()
logger.setLevel(logging.INFO)

table = boto3.resource("dynamodb").Table(os.environ["TABLE_NAME"])


def handler(event, context):
    order_id = (event.get("pathParameters") or {}).get("order_id")
    if not order_id:
        return _reply(400, {"message": "order_id is required"})
    if not (order_id.isascii() and order_id.isdigit() and len(order_id) <= 10):
        return _reply(400, {"message": "order_id must be a number"})

    try:
        item = table.get_item(Key={"order_id": order_id}).get("Item")
    except Exception:
        # Full detail for engineers in the log; nothing internal for the customer.
        logger.exception("GetItem failed for order_id=%s", order_id)
        return _reply(500, {"message": "Internal Server Error"})

    if not item:
        return _reply(404, {"message": "order not found"})
    return _reply(200, item)


def _reply(status, body):
    return {
        "statusCode": status,
        "headers": {"Content-Type": "application/json"},
        "body": json.dumps(body, default=str),
    }