resource "aws_apigatewayv2_api" "orders" {
  name          = "orders-api"
  protocol_type = "HTTP"
}

resource "aws_apigatewayv2_integration" "orders" {
  api_id                 = aws_apigatewayv2_api.orders.id
  integration_type       = "AWS_PROXY"
  integration_uri        = aws_lambda_function.orders_api.invoke_arn
  payload_format_version = "2.0"
}

resource "aws_apigatewayv2_route" "get_order" {
  api_id    = aws_apigatewayv2_api.orders.id
  route_key = "GET /orders/{order_id}"
  target    = "integrations/${aws_apigatewayv2_integration.orders.id}"
}

resource "aws_cloudwatch_log_group" "api_access" {
  name              = "/aws/apigateway/orders-api-access"
  retention_in_days = 7
}

resource "aws_apigatewayv2_stage" "default" {
  api_id      = aws_apigatewayv2_api.orders.id
  name        = "$default"
  auto_deploy = true

  # Limit how fast anyone can call the API (protects Lambda, DynamoDB and the bill)
  default_route_settings {
    throttling_rate_limit  = 5
    throttling_burst_limit = 10
  }

  access_log_settings {
    destination_arn = aws_cloudwatch_log_group.api_access.arn
    format = jsonencode({
      requestId        = "$context.requestId"
      routeKey         = "$context.routeKey"
      status           = "$context.status"
      integrationError = "$context.integrationErrorMessage"
      latencyMs        = "$context.responseLatency"
    })
  }
}

# Allow this API, and only this API, to call the Lambda
resource "aws_lambda_permission" "api" {
  statement_id  = "AllowOrdersApi"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.orders_api.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_apigatewayv2_api.orders.execution_arn}/*/*"
}

output "orders_api_url" {
  value = aws_apigatewayv2_api.orders.api_endpoint
}


# Bedrock Guardrail for the triage: screens what goes in (logs) and what comes out (advice)
resource "aws_bedrock_guardrail" "triage" {
  name                      = "orders-api-triage"
  description               = "Screens triage input (log lines) and output (suggested fixes)"
  blocked_input_messaging   = "BLOCKED_INPUT"
  blocked_outputs_messaging = "BLOCKED_OUTPUT"

  # Input: catch instructions hidden in log text (indirect prompt injection)
  content_policy_config {
    filters_config {
      type            = "PROMPT_ATTACK"
      input_strength  = "HIGH"
      output_strength = "NONE"
    }
  }

  # Input and output: mask personal data and AWS keys if they ever appear in logs
  sensitive_information_policy_config {
    pii_entities_config {
      type   = "EMAIL"
      action = "ANONYMIZE"
    }
    pii_entities_config {
      type   = "PHONE"
      action = "ANONYMIZE"
    }
    pii_entities_config {
      type   = "AWS_ACCESS_KEY"
      action = "ANONYMIZE"
    }
    pii_entities_config {
      type   = "AWS_SECRET_KEY"
      action = "ANONYMIZE"
    }
  }
}


# A fixed, numbered version, so the triage always uses a reviewed configuration
resource "aws_bedrock_guardrail_version" "triage" {
  guardrail_arn = aws_bedrock_guardrail.triage.guardrail_arn
  description   = "v3: denied topic removed (false positives); unsafe-fix check moved to code"

  lifecycle {
    replace_triggered_by = [aws_bedrock_guardrail.triage]
  }
}