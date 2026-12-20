import os
import boto3
import hashlib
import hmac
from urllib.parse import unquote_plus

dynamodb = boto3.resource("dynamodb")
s3 = boto3.client("s3")
secrets = boto3.client("secretsmanager")

table = dynamodb.Table(os.environ["TABLE_NAME"])

def lambda_handler(event, context):

    secret = secrets.get_secret_value(
        SecretId=os.environ["SECRET_ARN"]
    )["SecretString"]

    processed = 0

    for record in event.get("Records", []):
        bucket = record["s3"]["bucket"]["name"]
        key = unquote_plus(record["s3"]["object"]["key"])
        parts = key.split("/")

        if len(parts) != 3 or parts[0] != "receipts":
            continue

        obj = s3.get_object(Bucket=bucket, Key=key)
        content = obj["Body"].read()

        signature = hmac.new(
            secret.encode(),
            content,
            hashlib.sha256
        ).hexdigest()

        table.update_item(
            Key={
                "user_id": parts[1],
                "expense_id": parts[2]
            },
            UpdateExpression="SET receipt_status = :s, receipt_size = :z, receipt_signature = :h",
            ConditionExpression="attribute_exists(expense_id)",
            ExpressionAttributeValues={
                ":s": "PROCESSED",
                ":z": len(content),
                ":h": signature
            }
        )

        processed += 1
        print("Receipt processed successfully")

    return {"processed": processed}
