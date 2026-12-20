terraform {
  required_version = ">= 1.10"

  backend "s3" {
    bucket       = "expense-tracker-tfstate-270178406997"
    key          = "aws/terraform.tfstate"
    region       = "eu-north-1"
    encrypt      = true
    use_lockfile = true
  }

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    archive = {
      source = "hashicorp/archive"
    }
    random = {
      source = "hashicorp/random"
    }
  }
}

provider "aws" {
  region = "eu-north-1"
}

locals {
  tenant_id = "14ed001d-b0d4-4dcc-9446-0d74f496f1e4"
  api_id    = "ea0c9c5a-64fe-4f65-8cf0-28f81f6e8104"
  prefix    = "expense-tracker"
}

data "aws_caller_identity" "current" {}

# DATABASE

resource "aws_dynamodb_table" "expenses" {
  name         = "expense-tracker-expenses"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "user_id"
  range_key    = "expense_id"

  attribute {
    name = "user_id"
    type = "S"
  }

  attribute {
    name = "expense_id"
    type = "S"
  }
}

# PRIVATE OBJECT STORAGE

resource "aws_s3_bucket" "receipts" {
  bucket        = "expense-tracker-receipts-${data.aws_caller_identity.current.account_id}"
  force_destroy = true
}

resource "aws_s3_bucket_public_access_block" "receipts" {
  bucket = aws_s3_bucket.receipts.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "receipts" {
  bucket = aws_s3_bucket.receipts.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# SECRETS MANAGER

resource "random_password" "receipt_key" {
  length  = 48
  special = false
}

resource "aws_secretsmanager_secret" "receipt_key" {
  name                    = "expense-tracker/receipt-signing-key"
  recovery_window_in_days = 0
}

resource "aws_secretsmanager_secret_version" "receipt_key" {
  secret_id     = aws_secretsmanager_secret.receipt_key.id
  secret_string = random_password.receipt_key.result
}

# IAM ROLES

resource "aws_iam_role" "api" {
  name = "expense-tracker-api-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role" "processor" {
  name = "expense-tracker-processor-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "api_logs" {
  role       = aws_iam_role.api.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

resource "aws_iam_role_policy_attachment" "processor_logs" {
  role       = aws_iam_role.processor.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

resource "aws_iam_role_policy" "api" {
  name = "expense-api-access"
  role = aws_iam_role.api.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["dynamodb:PutItem", "dynamodb:Query", "dynamodb:UpdateItem"]
        Resource = aws_dynamodb_table.expenses.arn
      },
      {
        Effect   = "Allow"
        Action   = ["s3:PutObject"]
        Resource = "${aws_s3_bucket.receipts.arn}/receipts/*"
      }
    ]
  })
}

resource "aws_iam_role_policy" "processor" {
  name = "expense-processor-access"
  role = aws_iam_role.processor.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["dynamodb:UpdateItem"]
        Resource = aws_dynamodb_table.expenses.arn
      },
      {
        Effect   = "Allow"
        Action   = ["s3:GetObject"]
        Resource = "${aws_s3_bucket.receipts.arn}/receipts/*"
      },
      {
        Effect   = "Allow"
        Action   = ["secretsmanager:GetSecretValue"]
        Resource = aws_secretsmanager_secret.receipt_key.arn
      }
    ]
  })
}

# CLOUDWATCH LOGS

resource "aws_cloudwatch_log_group" "api" {
  name              = "/aws/lambda/expense-tracker-api"
  retention_in_days = 7
}

resource "aws_cloudwatch_log_group" "processor" {
  name              = "/aws/lambda/expense-tracker-processor"
  retention_in_days = 7
}

# PACKAGE PYTHON CODE

data "archive_file" "api" {
  type        = "zip"
  source_file = "${path.module}/../../backend/api/handler.py"
  output_path = "${path.module}/api.zip"
}

data "archive_file" "processor" {
  type        = "zip"
  source_file = "${path.module}/../../backend/receipt_processor/handler.py"
  output_path = "${path.module}/processor.zip"
}

# BACKEND LAMBDA

resource "aws_lambda_function" "api" {
  function_name    = "expense-tracker-api"
  role             = aws_iam_role.api.arn
  runtime          = "python3.12"
  handler          = "handler.lambda_handler"
  filename         = data.archive_file.api.output_path
  source_code_hash = data.archive_file.api.output_base64sha256

  memory_size = 128
  timeout     = 20

  environment {
    variables = {
      TABLE_NAME  = aws_dynamodb_table.expenses.name
      BUCKET_NAME = aws_s3_bucket.receipts.id
    }
  }

  depends_on = [
    aws_iam_role_policy.api,
    aws_iam_role_policy_attachment.api_logs,
    aws_cloudwatch_log_group.api
  ]
}

# EVENT-DRIVEN LAMBDA

resource "aws_lambda_function" "processor" {
  function_name    = "expense-tracker-processor"
  role             = aws_iam_role.processor.arn
  runtime          = "python3.12"
  handler          = "handler.lambda_handler"
  filename         = data.archive_file.processor.output_path
  source_code_hash = data.archive_file.processor.output_base64sha256

  memory_size = 128
  timeout     = 20

  environment {
    variables = {
      TABLE_NAME = aws_dynamodb_table.expenses.name
      SECRET_ARN = aws_secretsmanager_secret.receipt_key.arn
    }
  }

  depends_on = [
    aws_iam_role_policy.processor,
    aws_iam_role_policy_attachment.processor_logs,
    aws_cloudwatch_log_group.processor,
    aws_secretsmanager_secret_version.receipt_key
  ]
}

# S3 EVENT TRIGGER

resource "aws_lambda_permission" "s3" {
  statement_id   = "AllowS3Invocation"
  action         = "lambda:InvokeFunction"
  function_name  = aws_lambda_function.processor.function_name
  principal      = "s3.amazonaws.com"
  source_arn     = aws_s3_bucket.receipts.arn
  source_account = data.aws_caller_identity.current.account_id
}

resource "aws_s3_bucket_notification" "receipts" {
  bucket = aws_s3_bucket.receipts.id

  lambda_function {
    lambda_function_arn = aws_lambda_function.processor.arn
    events              = ["s3:ObjectCreated:*"]
    filter_prefix       = "receipts/"
  }

  depends_on = [aws_lambda_permission.s3]
}

# HTTP API GATEWAY

resource "aws_apigatewayv2_api" "api" {
  name          = "expense-tracker-api"
  protocol_type = "HTTP"

  cors_configuration {
    allow_origins = [
      "http://localhost:5500",
      "https://expense-tracker-270178406997.web.app",
      "https://expense-tracker-270178406997.firebaseapp.com"
    ]

    allow_methods = ["GET", "POST", "OPTIONS"]
    allow_headers = ["authorization", "content-type"]
    max_age       = 300
  }
}

# MICROSOFT ENTRA ID AUTHENTICATION

resource "aws_apigatewayv2_authorizer" "entra" {
  api_id           = aws_apigatewayv2_api.api.id
  authorizer_type  = "JWT"
  name             = "Microsoft-Entra-ID"
  identity_sources = ["$request.header.Authorization"]

  jwt_configuration {
    audience = [local.api_id]
    issuer   = "https://login.microsoftonline.com/${local.tenant_id}/v2.0"
  }
}

resource "aws_apigatewayv2_integration" "api" {
  api_id                 = aws_apigatewayv2_api.api.id
  integration_type       = "AWS_PROXY"
  integration_uri        = aws_lambda_function.api.invoke_arn
  payload_format_version = "2.0"
  integration_method     = "POST"
}

resource "aws_apigatewayv2_route" "expenses" {
  for_each = toset(["GET /expenses", "POST /expenses"])

  api_id               = aws_apigatewayv2_api.api.id
  route_key            = each.value
  target               = "integrations/${aws_apigatewayv2_integration.api.id}"
  authorization_type   = "JWT"
  authorizer_id        = aws_apigatewayv2_authorizer.entra.id
  authorization_scopes = ["access_as_user"]
}

resource "aws_apigatewayv2_stage" "default" {
  api_id      = aws_apigatewayv2_api.api.id
  name        = "$default"
  auto_deploy = true

  default_route_settings {
    throttling_burst_limit = 10
    throttling_rate_limit  = 5
  }
}

resource "aws_lambda_permission" "api_gateway" {
  statement_id  = "AllowAPIGateway"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.api.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_apigatewayv2_api.api.execution_arn}/*/*/expenses"
}

# OUTPUTS

output "api_url" {
  value = aws_apigatewayv2_api.api.api_endpoint
}

output "receipts_bucket" {
  value = aws_s3_bucket.receipts.id
}

output "database_name" {
  value = aws_dynamodb_table.expenses.name
}

output "secret_arn" {
  value = aws_secretsmanager_secret.receipt_key.arn
}
