# Read-only access so the triage can compare live settings with Terraform's
data "aws_iam_policy_document" "triage_settings_check" {
  statement {
    sid       = "ReadOrdersFunctionSettings"
    actions   = ["lambda:GetFunctionConfiguration", "lambda:GetPolicy"]
    resources = [aws_lambda_function.orders_api.arn]
  }
  statement {
    sid       = "ReadOrdersRolePolicy"
    actions   = ["iam:GetRolePolicy"]
    resources = [aws_iam_role.orders_api.arn]
  }
}

resource "aws_iam_role_policy" "triage_settings_check" {
  name   = "orders-api-triage-settings-check"
  role   = aws_iam_role.triage.id
  policy = data.aws_iam_policy_document.triage_settings_check.json
}