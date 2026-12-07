# Who may use this role: only the Lambda service
data "aws_iam_policy_document" "lambda_trust" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "orders_api" {
  name               = "orders-api-lambda"
  assume_role_policy = data.aws_iam_policy_document.lambda_trust.json
}

# What the role may do: read one order, and write its own logs
data "aws_iam_policy_document" "orders_api" {
  statement {
    sid       = "ReadOneOrder"
    actions   = ["dynamodb:GetItem"]
    resources = [aws_dynamodb_table.orders.arn]
  }
  statement {
    sid       = "WriteOwnLogs"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["arn:aws:logs:eu-west-2:*:log-group:/aws/lambda/orders-api:*"]
  }
}

resource "aws_iam_role_policy" "orders_api" {
  name   = "orders-api-least-privilege"
  role   = aws_iam_role.orders_api.id
  policy = data.aws_iam_policy_document.orders_api.json
}