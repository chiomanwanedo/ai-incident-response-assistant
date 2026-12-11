resource "aws_cloudwatch_metric_alarm" "orders_api_5xx" {
  alarm_name        = "orders-api-5xx"
  alarm_description = "3 or more 5xx responses from the orders API in 1 minute"
  namespace         = "AWS/ApiGateway"
  metric_name       = "5xx"
  dimensions = {
    ApiId = aws_apigatewayv2_api.orders.id
  }
  statistic           = "Sum"
  period              = 60
  evaluation_periods  = 1
  threshold           = 3
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"

  alarm_actions = [aws_sns_topic.incident_alerts.arn]
  ok_actions    = [aws_sns_topic.incident_alerts.arn]
}
