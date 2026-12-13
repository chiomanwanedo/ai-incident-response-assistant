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
}

resource "aws_iam_role_policy" "triage_bedrock" {
  name   = "orders-api-triage-bedrock"
  role   = aws_iam_role.triage.id
  policy = data.aws_iam_policy_document.triage_bedrock.json
}
