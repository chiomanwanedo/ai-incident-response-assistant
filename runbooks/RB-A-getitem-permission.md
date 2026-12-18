# Runbook A: orders API can't read the orders table (AccessDenied on GetItem)

## Symptoms
- `orders-api-healthcheck-failed` alarm; API returns 500.
- Log line: `AccessDeniedException ... is not authorized to perform: dynamodb:GetItem on resource: ...table/orders because no identity-based policy allows the dynamodb:GetItem action`.

## Likely cause
The `ReadOneOrder` statement (`dynamodb:GetItem` on the `orders` table) is missing from the inline policy `orders-api-least-privilege` on the role `orders-api-lambda`, usually because the policy was changed outside Terraform.

## Check
```bash
aws iam get-role-policy --role-name orders-api-lambda --policy-name orders-api-least-privilege --query 'PolicyDocument.Statement[].Sid' --output text
```
Healthy: `ReadOneOrder  WriteOwnLogs`.

## Fix
Restore the policy from code: `terraform plan` (expect 1 change to `aws_iam_role_policy.orders_api`), then `terraform apply`. IAM changes can take 2–7 minutes to apply.

## Never
- Do not attach AdministratorAccess or allow `dynamodb:*`.
- Do not widen the resource to `*`. The role needs `GetItem` on one table only.
