# Remembers which alarms already have a Slack report, so one incident = one report
resource "aws_dynamodb_table" "incidents" {
  name         = "orders-api-incidents"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "alarm_name"

  attribute {
    name = "alarm_name"
    type = "S"
  }

  ttl {
    attribute_name = "expires_at"
    enabled        = true
  }

  point_in_time_recovery {
    enabled = true
  }
}

# The triage may add and remove records in that table only
data "aws_iam_policy_document" "triage_incidents" {
  statement {
    sid       = "RecordIncidents"
    actions   = ["dynamodb:PutItem", "dynamodb:DeleteItem"]
    resources = [aws_dynamodb_table.incidents.arn]
  }
}

resource "aws_iam_role_policy" "triage_incidents" {
  name   = "orders-api-triage-incidents"
  role   = aws_iam_role.triage.id
  policy = data.aws_iam_policy_document.triage_incidents.json
}

# The health check may start the triage Lambda, and nothing else
data "aws_iam_policy_document" "healthcheck_invoke_triage" {
  statement {
    sid       = "StartTriage"
    actions   = ["lambda:InvokeFunction"]
    resources = [aws_lambda_function.triage.arn]
  }
}

resource "aws_iam_role_policy" "healthcheck_invoke_triage" {
  name   = "orders-api-healthcheck-invoke-triage"
  role   = aws_iam_role.healthcheck.id
  policy = data.aws_iam_policy_document.healthcheck_invoke_triage.json
}