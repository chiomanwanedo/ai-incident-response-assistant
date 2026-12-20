data "archive_file" "healthcheck" {
  type        = "zip"
  source_dir  = "${path.module}/src/healthcheck"
  output_path = "${path.module}/build/healthcheck.zip"
}

resource "aws_cloudwatch_log_group" "healthcheck" {
  name              = "/aws/lambda/orders-api-healthcheck"
  retention_in_days = 7
}

resource "aws_iam_role" "healthcheck" {
  name               = "orders-api-healthcheck"
  assume_role_policy = data.aws_iam_policy_document.lambda_trust.json
}

data "aws_iam_policy_document" "healthcheck" {
  statement {
    sid       = "WriteOwnLogs"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["${aws_cloudwatch_log_group.healthcheck.arn}:*"]
  }
}

resource "aws_iam_role_policy" "healthcheck" {
  name   = "orders-api-healthcheck-logs"
  role   = aws_iam_role.healthcheck.id
  policy = data.aws_iam_policy_document.healthcheck.json
}

resource "aws_lambda_function" "healthcheck" {
  function_name    = "orders-api-healthcheck"
  role             = aws_iam_role.healthcheck.arn
  runtime          = "python3.12"
  handler          = "app.handler"
  filename         = data.archive_file.healthcheck.output_path
  source_code_hash = data.archive_file.healthcheck.output_base64sha256
  timeout          = 10

  environment {
    variables = {
      HEALTH_URL      = "${aws_apigatewayv2_api.orders.api_endpoint}/orders/1001"
      TRIAGE_FUNCTION = aws_lambda_function.triage.function_name
    }
  }

  depends_on = [aws_cloudwatch_log_group.healthcheck, aws_iam_role_policy.healthcheck]
}

resource "aws_cloudwatch_event_rule" "healthcheck" {
  name                = "orders-api-healthcheck-every-minute"
  schedule_expression = "rate(1 minute)"
}

resource "aws_cloudwatch_event_target" "healthcheck" {
  rule = aws_cloudwatch_event_rule.healthcheck.name
  arn  = aws_lambda_function.healthcheck.arn
}

resource "aws_lambda_permission" "healthcheck_schedule" {
  statement_id  = "AllowEventBridgeSchedule"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.healthcheck.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.healthcheck.arn
}

resource "aws_cloudwatch_metric_alarm" "healthcheck_failed" {
  alarm_name        = "orders-api-healthcheck-failed"
  alarm_description = "Health check on /orders/1001 failed, or stopped running, in the last 5 minutes"
  namespace         = "AWS/Lambda"
  metric_name       = "Errors"
  dimensions = {
    FunctionName = aws_lambda_function.healthcheck.function_name
  }
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "breaching"
  alarm_actions       = [aws_sns_topic.incident_alerts.arn]
  ok_actions          = [aws_sns_topic.incident_alerts.arn]
}

resource "aws_lambda_function_event_invoke_config" "healthcheck" {
  function_name          = aws_lambda_function.healthcheck.function_name
  maximum_retry_attempts = 0
}
