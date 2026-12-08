data "archive_file" "orders_api" {
  type        = "zip"
  source_dir  = "${path.module}/src/orders_api"
  output_path = "${path.module}/build/orders_api.zip"
}

resource "aws_lambda_function" "orders_api" {
  function_name    = "orders-api"
  role             = aws_iam_role.orders_api.arn
  runtime          = "python3.12"
  handler          = "app.handler"
  filename         = data.archive_file.orders_api.output_path
  source_code_hash = data.archive_file.orders_api.output_base64sha256
  timeout          = 5

  environment {
    variables = {
      TABLE_NAME = aws_dynamodb_table.orders.name
    }
  }

  depends_on = [aws_cloudwatch_log_group.orders_api]
}