resource "aws_bedrock_inference_profile" "triage" {
  name        = "orders-api-triage"
  description = "Nova Lite for incident triage diagnoses"

  model_source {
    copy_from = "arn:aws:bedrock:${data.aws_region.current_region.region}::foundation-model/amazon.nova-lite-v1:0"
  }

  tags = {
    Component = "triage-ai"
  }
}

data "aws_iam_policy_document" "triage_bedrock" {
  statement {
    sid       = "UseTheTriageProfile"
    actions   = ["bedrock:InvokeModel"]
    resources = [aws_bedrock_inference_profile.triage.arn]
  }

  statement {
    sid       = "ModelOnlyThroughTheProfile"
    actions   = ["bedrock:InvokeModel"]
    resources = ["arn:aws:bedrock:${data.aws_region.current_region.region}::foundation-model/amazon.nova-lite-v1:0"]

    condition {
      test     = "StringEquals"
      variable = "bedrock:InferenceProfileArn"
      values   = [aws_bedrock_inference_profile.triage.arn]
    }
  }

  statement {
    sid       = "ApplyTriageGuardrail"
    actions   = ["bedrock:ApplyGuardrail"]
    resources = [aws_bedrock_guardrail.triage.guardrail_arn]
  }
}

resource "aws_iam_role_policy" "triage_bedrock" {
  name   = "orders-api-triage-bedrock"
  role   = aws_iam_role.triage.id
  policy = data.aws_iam_policy_document.triage_bedrock.json
}

# Where Bedrock records every model call
resource "aws_cloudwatch_log_group" "bedrock_invocations" {
  name              = "/aws/bedrock/model-invocations"
  retention_in_days = 7
}

# The role Bedrock itself uses to write those records
resource "aws_iam_role" "bedrock_logging" {
  name = "bedrock-invocation-logging"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "bedrock.amazonaws.com" }
      Action    = "sts:AssumeRole"
      Condition = {
        StringEquals = { "aws:SourceAccount" = data.aws_caller_identity.current_account.account_id }
        ArnLike      = { "aws:SourceArn" = "arn:aws:bedrock:${data.aws_region.current_region.region}:${data.aws_caller_identity.current_account.account_id}:*" }
      }
    }]
  })
}

resource "aws_iam_role_policy" "bedrock_logging" {
  name = "write-invocation-logs-only"
  role = aws_iam_role.bedrock_logging.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
      Resource = "${aws_cloudwatch_log_group.bedrock_invocations.arn}:*"
    }]
  })
}

# Turn on model invocation logging for this account and Region
resource "aws_bedrock_model_invocation_logging_configuration" "this" {
  depends_on = [aws_iam_role_policy.bedrock_logging]

  logging_config {
    text_data_delivery_enabled      = true
    image_data_delivery_enabled     = false
    embedding_data_delivery_enabled = false

    cloudwatch_config {
      log_group_name = aws_cloudwatch_log_group.bedrock_invocations.name
      role_arn       = aws_iam_role.bedrock_logging.arn
    }
  }
}