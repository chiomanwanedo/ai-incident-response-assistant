# Source documents for the knowledge base: the runbooks in ./runbooks
resource "aws_s3_bucket" "runbooks" {
  bucket = "orders-api-runbooks-${data.aws_caller_identity.current_account.account_id}"
}

resource "aws_s3_bucket_public_access_block" "runbooks" {
  bucket                  = aws_s3_bucket.runbooks.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Upload every .md file in ./runbooks; re-uploads when a file changes
resource "aws_s3_object" "runbooks" {
  for_each = fileset("${path.module}/runbooks", "*.md")

  bucket = aws_s3_bucket.runbooks.id
  key    = each.value
  source = "${path.module}/runbooks/${each.value}"
  etag   = filemd5("${path.module}/runbooks/${each.value}")
}


# Where the knowledge base stores the searchable (embedded) versions of the runbooks
resource "aws_s3vectors_vector_bucket" "kb" {
  vector_bucket_name = "orders-api-runbook-vectors"
}

resource "aws_s3vectors_index" "kb" {
  vector_bucket_name = aws_s3vectors_vector_bucket.kb.vector_bucket_name
  index_name         = "runbooks"
  data_type          = "float32"
  dimension          = 1024 # Titan Text Embeddings V2 output size
  distance_metric    = "cosine"

  # Bedrock stores each chunk's text as metadata; it's too big to be filterable
  metadata_configuration {
    non_filterable_metadata_keys = ["AMAZON_BEDROCK_TEXT", "AMAZON_BEDROCK_METADATA"]
  }
}
locals {
  embedding_model_arn = "arn:aws:bedrock:${data.aws_region.current_region.region}::foundation-model/amazon.titan-embed-text-v2:0"
}

# The knowledge base's own role: read the runbooks, embed them, write the vectors
resource "aws_iam_role" "kb" {
  name = "orders-api-runbooks-kb"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "bedrock.amazonaws.com" }
      Action    = "sts:AssumeRole"
      Condition = {
        StringEquals = { "aws:SourceAccount" = data.aws_caller_identity.current_account.account_id }
      }
    }]
  })
}

data "aws_iam_policy_document" "kb" {
  statement {
    sid       = "EmbedWithTitan"
    actions   = ["bedrock:InvokeModel"]
    resources = [local.embedding_model_arn]
  }
  statement {
    sid       = "ListRunbooks"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.runbooks.arn]
  }
  statement {
    sid       = "ReadRunbooks"
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.runbooks.arn}/*"]
  }
  statement {
    sid       = "UseRunbookIndex"
    actions   = ["s3vectors:PutVectors", "s3vectors:GetVectors", "s3vectors:DeleteVectors", "s3vectors:QueryVectors", "s3vectors:GetIndex"]
    resources = [aws_s3vectors_index.kb.index_arn]
  }
}

resource "aws_iam_role_policy" "kb" {
  name   = "orders-api-runbooks-kb"
  role   = aws_iam_role.kb.id
  policy = data.aws_iam_policy_document.kb.json
}

resource "aws_bedrockagent_knowledge_base" "runbooks" {
  name     = "orders-api-runbooks"
  role_arn = aws_iam_role.kb.arn

  knowledge_base_configuration {
    type = "VECTOR"
    vector_knowledge_base_configuration {
      embedding_model_arn = local.embedding_model_arn
      embedding_model_configuration {
        bedrock_embedding_model_configuration {
          dimensions          = 1024
          embedding_data_type = "FLOAT32"
        }
      }
    }
  }

  storage_configuration {
    type = "S3_VECTORS"
    s3_vectors_configuration {
      index_arn = aws_s3vectors_index.kb.index_arn
    }
  }

  depends_on = [aws_iam_role_policy.kb]
}

resource "aws_bedrockagent_data_source" "runbooks" {
  name              = "runbooks-s3"
  knowledge_base_id = aws_bedrockagent_knowledge_base.runbooks.id

  data_source_configuration {
    type = "S3"
    s3_configuration {
      bucket_arn = aws_s3_bucket.runbooks.arn
    }
  }

  # Each runbook is short: keep it whole, so the triage always gets the complete runbook
  vector_ingestion_configuration {
    chunking_configuration {
      chunking_strategy = "NONE"
    }
  }
}

# The triage may search this knowledge base, and nothing else
resource "aws_iam_role_policy" "triage_kb" {
  name = "orders-api-triage-runbook-search"
  role = aws_iam_role.triage.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "SearchRunbooks"
      Effect   = "Allow"
      Action   = "bedrock:Retrieve"
      Resource = aws_bedrockagent_knowledge_base.runbooks.arn
    }]
  })
}
