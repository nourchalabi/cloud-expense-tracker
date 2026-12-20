import os
import json
import uuid
import base64
import boto3

from decimal import Decimal
from datetime import date, datetime, timezone
from boto3.dynamodb.conditions import Key

dynamodb = boto3.resource("dynamodb")
s3 = boto3.client("s3")

table = dynamodb.Table(os.environ["TABLE_NAME"])
bucket = os.environ["BUCKET_NAME"]


def response(status, data):
    return {
        "statusCode": status,
        "headers": {
            "Content-Type": "application/json"
        },
        "body": json.dumps(data, default=str)
    }


def lambda_handler(event, context):

    try:
        claims = event.get("requestContext", {}).get(
            "authorizer", {}
        ).get("jwt", {}).get("claims", {})

        user_id = claims.get("oid")

        if not user_id:
            return response(401, {"error": "Unauthorized"})

        if "access_as_user" not in claims.get("scp", "").split():
            return response(403, {"error": "Forbidden"})

        user_id = str(uuid.UUID(user_id))

        method = event["requestContext"]["http"]["method"]

        if method == "GET":
            items = []
            params = {
                "KeyConditionExpression":
                    Key("user_id").eq(user_id)
            }

            while True:
                result = table.query(**params)
                items.extend(result.get("Items", []))

                if not result.get("LastEvaluatedKey"):
                    break

                params["ExclusiveStartKey"] = result["LastEvaluatedKey"]

            items.sort(
                key=lambda x: x["created_at"],
                reverse=True
            )

            return response(200, items)

        if method == "POST":

            try:
                body = event.get("body") or "{}"

                if event.get("isBase64Encoded"):
                    body = base64.b64decode(body).decode("utf-8")

                data = json.loads(body)

                name = data["name"].strip()
                amount = Decimal(str(data["amount"]))
                expense_date = date.fromisoformat(data["date"])

                if not name or len(name) > 150:
                    raise ValueError()

                if not amount.is_finite() or not (
                    Decimal("0.01") <= amount <= Decimal("1000000")
                ):
                    raise ValueError()

                if amount != amount.quantize(Decimal("0.01")):
                    raise ValueError()

                receipt = data.get("receipt")
                receipt_bytes = None
                content_type = None

                if receipt:
                    content_type = receipt["contentType"]

                    if content_type not in (
                        "image/jpeg",
                        "image/png",
                        "application/pdf"
                    ):
                        raise ValueError()

                    receipt_bytes = base64.b64decode(
                        receipt["base64"], validate=True
                    )

                    if not 0 < len(receipt_bytes) <= 2 * 1024 * 1024:
                        raise ValueError()

            except (ValueError, KeyError, TypeError, AttributeError, ArithmeticError):
                return response(400, {"error": "Invalid expense or receipt"})

            expense_id = str(uuid.uuid4())

            item = {
                "user_id": user_id,
                "expense_id": expense_id,
                "name": name,
                "amount": amount,
                "date": expense_date.isoformat(),
                "created_at": datetime.now(timezone.utc).isoformat(),
                "receipt_status": "NO_RECEIPT"
            }

            if receipt_bytes:
                item["receipt_status"] = "PENDING"
                item["receipt_key"] = f"receipts/{user_id}/{expense_id}"

            table.put_item(Item=item)

            if receipt_bytes:
                try:
                    s3.put_object(
                        Bucket=bucket,
                        Key=item["receipt_key"],
                        Body=receipt_bytes,
                        ContentType=content_type
                    )
                except Exception:
                    table.update_item(
                        Key={
                            "user_id": user_id,
                            "expense_id": expense_id
                        },
                        UpdateExpression="SET receipt_status = :s",
                        ExpressionAttributeValues={
                            ":s": "UPLOAD_FAILED"
                        }
                    )
                    item["receipt_status"] = "UPLOAD_FAILED"

            return response(201, item)

        return response(405, {"error": "Method not allowed"})

    except Exception as error:
        print(type(error).__name__)
        return response(500, {"error": "Internal server error"})
