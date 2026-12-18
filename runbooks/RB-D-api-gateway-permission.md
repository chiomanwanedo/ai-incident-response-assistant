# Runbook D: API Gateway can't invoke the orders Lambda

## Symptoms
- `orders-api-healthcheck-failed` alarm; API returns 500.
- **No new error lines** in `/aws/lambda/orders-api`: the Lambda never runs, so it writes nothing.
- The 5xx alarm may stay quiet (one health check a minute is below its threshold of 3).

## Likely cause
The orders Lambda's resource-based policy no longer allows `apigateway.amazonaws.com` to invoke it (statement `AllowOrdersApi` removed), usually by a change outside Terraform.

## Check
```bash
aws lambda get-policy --function-name orders-api --query 'Policy' --output text
```
Healthy: contains `apigateway.amazonaws.com` and the `AllowOrdersApi` statement.

## Fix
Restore the permission from code: `terraform plan` (expect 1 to add, `aws_lambda_permission.api`), then `terraform apply`. Takes effect in seconds.

## Never
- Do not remove the `source_arn` condition, or allow any principal to invoke the function. Only this API should be able to call it.
