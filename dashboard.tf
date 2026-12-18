# One screen for the whole system: alarms, API, Lambdas, Bedrock, Guardrail
locals {
  region = data.aws_region.current_region.region
}

resource "aws_cloudwatch_dashboard" "incident" {
  dashboard_name = "orders-api-incident-response"

  dashboard_body = jsonencode({
    widgets = [
      {
        type = "alarm", x = 0, y = 0, width = 24, height = 3
        properties = {
          title = "Alarms"
          alarms = [
            aws_cloudwatch_metric_alarm.healthcheck_failed.arn,
            aws_cloudwatch_metric_alarm.orders_api_5xx.arn,
          ]
        }
      },
      {
        type = "metric", x = 0, y = 3, width = 12, height = 6
        properties = {
          title = "API: requests and 5xx errors", region = local.region, view = "timeSeries", stat = "Sum", period = 60
          metrics = [
            ["AWS/ApiGateway", "Count", "ApiId", aws_apigatewayv2_api.orders.id],
            ["AWS/ApiGateway", "5xx", "ApiId", aws_apigatewayv2_api.orders.id],
          ]
        }
      },
      {
        type = "metric", x = 12, y = 3, width = 12, height = 6
        properties = {
          title = "API: latency (ms)", region = local.region, view = "timeSeries", period = 60
          metrics = [
            ["AWS/ApiGateway", "Latency", "ApiId", aws_apigatewayv2_api.orders.id, { stat = "p50", label = "p50" }],
            ["AWS/ApiGateway", "Latency", "ApiId", aws_apigatewayv2_api.orders.id, { stat = "p95", label = "p95" }],
          ]
        }
      },
      {
        type = "metric", x = 0, y = 9, width = 12, height = 6
        properties = {
          title = "Lambda errors", region = local.region, view = "timeSeries", stat = "Sum", period = 60
          metrics = [
            ["AWS/Lambda", "Errors", "FunctionName", aws_lambda_function.orders_api.function_name],
            ["AWS/Lambda", "Errors", "FunctionName", aws_lambda_function.healthcheck.function_name],
            ["AWS/Lambda", "Errors", "FunctionName", aws_lambda_function.triage.function_name],
          ]
        }
      },
      {
        type = "metric", x = 12, y = 9, width = 12, height = 6
        properties = {
          title = "Lambda duration (ms)", region = local.region, view = "timeSeries", stat = "Average", period = 60
          metrics = [
            ["AWS/Lambda", "Duration", "FunctionName", aws_lambda_function.orders_api.function_name],
            ["AWS/Lambda", "Duration", "FunctionName", aws_lambda_function.triage.function_name],
          ]
        }
      },
      {
        type = "metric", x = 0, y = 15, width = 12, height = 6
        properties = {
          title = "Bedrock: tokens per diagnosis", region = local.region, view = "timeSeries", period = 300
          metrics = [
            [{ expression = "SEARCH('Namespace=\"AWS/Bedrock\" MetricName=\"InputTokenCount\"', 'Sum', 300)", id = "tin", label = "Input tokens" }],
            [{ expression = "SEARCH('Namespace=\"AWS/Bedrock\" MetricName=\"OutputTokenCount\"', 'Sum', 300)", id = "tout", label = "Output tokens" }],
          ]
        }
      },
      {
        type = "metric", x = 12, y = 15, width = 12, height = 6
        properties = {
          title = "Bedrock: latency, throttles and Guardrail", region = local.region, view = "timeSeries", period = 300
          metrics = [
            [{ expression = "SEARCH('Namespace=\"AWS/Bedrock\" MetricName=\"InvocationLatency\"', 'Average', 300)", id = "lat", label = "Latency (ms)" }],
            [{ expression = "SEARCH('Namespace=\"AWS/Bedrock\" MetricName=\"InvocationThrottles\"', 'Sum', 300)", id = "thr", label = "Throttles" }],
            [{ expression = "SEARCH('MetricName=\"InvocationsIntervened\"', 'Sum', 300)", id = "grd", label = "Guardrail interventions" }],
          ]
        }
      },
    ]
  })
}