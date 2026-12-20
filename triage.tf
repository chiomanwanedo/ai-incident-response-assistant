data "aws_caller_identity" "current_account" {}
data "aws_region" "current_region" {}

locals {
  slack_param_name = "/incident-triage/slack-webhook-url"
  slack_param_arn  = "arn:aws:ssm:${data.aws_region.current_region.region}:${data.aws_caller_identity.current_account.account_id}:parameter${local.slack_param_name}"
}

data "archive_file" "triage" {
  type        = "zip"
  source_dir  = "${path.module}/src/triage"
  output_path = "${path.module}/build/triage.zip"
}

resource "aws_cloudwatch_log_group" "triage" {
  name              = "/aws/lambda/orders-api-triage"
  retention_in_days = 7
}

resource "aws_iam_role" "triage" {
  name               = "orders-api-triage"
  assume_role_policy = data.aws_iam_policy_document.lambda_trust.json
}

data "aws_iam_policy_document" "triage" {
  statement {
    sid       = "WriteOwnLogs"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["${aws_cloudwatch_log_group.triage.arn}:*"]
  }

  statement {
    sid       = "ReadOrdersApiLogs"
    actions   = ["logs:FilterLogEvents"]
    resources = [aws_cloudwatch_log_group.orders_api.arn, "${aws_cloudwatch_log_group.orders_api.arn}:*"]
  }

  statement {
    sid       = "ReadSlackWebhook"
    actions   = ["ssm:GetParameter"]
    resources = [local.slack_param_arn]
  }
}

resource "aws_iam_role_policy" "triage" {
  name   = "orders-api-triage-least-privilege"
  role   = aws_iam_role.triage.id
  policy = data.aws_iam_policy_document.triage.json
}

resource "aws_lambda_function" "triage" {
  function_name    = "orders-api-triage"
  role             = aws_iam_role.triage.arn
  runtime          = "python3.12"
  handler          = "app.handler"
  filename         = data.archive_file.triage.output_path
  source_code_hash = data.archive_file.triage.output_base64sha256
  timeout          = 30

  environment {
    variables = {
      APP_LOG_GROUP     = aws_cloudwatch_log_group.orders_api.name
      SLACK_PARAM       = local.slack_param_name
      WINDOW_MINUTES    = "10"
      MODEL_ID          = aws_bedrock_inference_profile.triage.arn
      GUARDRAIL_ID      = aws_bedrock_guardrail.triage.guardrail_id
      GUARDRAIL_VERSION = aws_bedrock_guardrail_version.triage.version
      EXPECTED_TABLE    = aws_dynamodb_table.orders.name
      ORDERS_FUNCTION   = aws_lambda_function.orders_api.function_name
      EXPECTED_HANDLER  = aws_lambda_function.orders_api.handler
      ORDERS_ROLE       = aws_iam_role.orders_api.name
      ORDERS_POLICY     = aws_iam_role_policy.orders_api.name
      KNOWLEDGE_BASE_ID = aws_bedrockagent_knowledge_base.runbooks.id
      INCIDENTS_TABLE   = aws_dynamodb_table.incidents.name
    }
  }

  depends_on = [aws_cloudwatch_log_group.triage, aws_iam_role_policy.triage]
}

resource "aws_lambda_function_event_invoke_config" "triage" {
  function_name          = aws_lambda_function.triage.function_name
  maximum_retry_attempts = 0
}

resource "aws_sns_topic_subscription" "triage" {
  topic_arn = aws_sns_topic.incident_alerts.arn
  protocol  = "lambda"
  endpoint  = aws_lambda_function.triage.arn
}

resource "aws_lambda_permission" "triage_from_sns" {
  statement_id  = "AllowAlarmTopic"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.triage.function_name
  principal     = "sns.amazonaws.com"
  source_arn    = aws_sns_topic.incident_alerts.arn
}
