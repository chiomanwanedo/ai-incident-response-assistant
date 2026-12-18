# Runbook B: orders API points at the wrong table (TABLE_NAME)

## Symptoms
- `orders-api-healthcheck-failed` alarm; API returns 500.
- Log line names a table other than `orders`, for example `AccessDeniedException ... table/orders-missing`, or `ResourceNotFoundException`.

## Likely cause
The orders Lambda's `TABLE_NAME` environment variable no longer says `orders`. The role correctly allows `GetItem` on `orders` only, so any other table name is refused. This is a configuration mistake, not a missing permission.

## Check
```bash
aws lambda get-function-configuration --function-name orders-api --query 'Environment.Variables.TABLE_NAME' --output text
```
Healthy: `orders`.

## Fix
Restore the setting from code: `terraform plan` (expect 1 change to `aws_lambda_function.orders_api`), then `terraform apply`. Takes effect in seconds.

## Never
- Do not grant the role access to the other table, or to all tables. The permission is correct; the setting is wrong.
