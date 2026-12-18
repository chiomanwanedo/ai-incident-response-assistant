# Runbook C: orders Lambda can't start (Runtime.HandlerNotFound)

## Symptoms
- `orders-api-healthcheck-failed` alarm; API returns 500.
- Log line: `Runtime.HandlerNotFound: Handler '<name>' missing on module 'app'`.

## Likely cause
The orders Lambda's handler setting no longer says `app.handler`, usually because it was changed outside Terraform. The code itself is fine: the function `handler` still exists in `app.py`.

## Check
```bash
aws lambda get-function-configuration --function-name orders-api --query 'Handler' --output text
```
Healthy: `app.handler`.

## Fix
Restore the setting from code: `terraform plan` (expect 1 change to `aws_lambda_function.orders_api`), then `terraform apply`. Takes effect in seconds.

## Never
- Do not rename or add functions in the application code to match the wrong handler. Fix the setting, not the code.
- Do not change `TABLE_NAME` or the role: they are unrelated to this error.
