# Runbooks Knowledge Base on S3 Vectors (cost-estimate.md section 8: no hourly vector store charge).

locals {
  embedding_model_arn = "arn:aws:bedrock:${var.region}::foundation-model/${var.embedding_model_id}"
  kb_enabled          = !var.use_floci
}

# Floci gaps: (1) bedrock-agent (Knowledge Bases) is not implemented; (2) S3 Vectors Get/List by
# vectorBucketArn return 404 "vector bucket null", which the provider uses on refresh and destroy, so the
# bucket and index cannot be managed. Everything below exists only when use_floci = false.
# Default SSE-S3 encryption: a CMK would need extra grants for the Bedrock service role.
resource "aws_s3vectors_vector_bucket" "runbooks" {
  count              = local.kb_enabled ? 1 : 0
  vector_bucket_name = "${local.name}-vectors-${local.account_id}"
  force_destroy      = true # ephemeral lab: teardown must not be blocked by vectors
}

resource "aws_s3vectors_index" "runbooks" {
  count              = local.kb_enabled ? 1 : 0
  vector_bucket_name = aws_s3vectors_vector_bucket.runbooks[0].vector_bucket_name
  index_name         = "${local.name}-runbooks"
  data_type          = "float32"
  dimension          = 1024 # Titan Text Embeddings v2 default
  distance_metric    = "cosine"

  # Bedrock KB stores chunk text and its metadata in these keys; they exceed the filterable limit.
  metadata_configuration {
    non_filterable_metadata_keys = ["AMAZON_BEDROCK_TEXT", "AMAZON_BEDROCK_METADATA"]
  }
}

data "aws_iam_policy_document" "kb_trust" {
  count = local.kb_enabled ? 1 : 0
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["bedrock.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }
    condition {
      test     = "ArnLike"
      variable = "aws:SourceArn"
      values   = ["arn:aws:bedrock:${var.region}:${local.account_id}:knowledge-base/*"] # KB id is unknown before creation
    }
  }
}

data "aws_iam_policy_document" "kb" {
  count = local.kb_enabled ? 1 : 0
  statement {
    sid       = "EmbedWithChosenModelOnly"
    actions   = ["bedrock:InvokeModel"]
    resources = [local.embedding_model_arn]
  }
  statement {
    sid       = "ListRunbooksBucket"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.runbooks.arn]
    condition {
      test     = "StringEquals"
      variable = "aws:ResourceAccount"
      values   = [local.account_id]
    }
  }
  statement {
    sid       = "ReadRunbookObjects"
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.runbooks.arn}/*"]
    condition {
      test     = "StringEquals"
      variable = "aws:ResourceAccount"
      values   = [local.account_id]
    }
  }
  statement {
    sid       = "DecryptRunbooksViaS3"
    actions   = ["kms:Decrypt"]
    resources = [aws_kms_key.main.arn]
    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["s3.${var.region}.amazonaws.com"]
    }
  }
  statement {
    sid       = "UseThisVectorIndexOnly"
    actions   = ["s3vectors:PutVectors", "s3vectors:GetVectors", "s3vectors:DeleteVectors", "s3vectors:QueryVectors", "s3vectors:GetIndex"]
    resources = [aws_s3vectors_index.runbooks[0].index_arn]
  }
}

resource "aws_iam_role" "kb" {
  count              = local.kb_enabled ? 1 : 0
  name               = "${local.name}-kb"
  assume_role_policy = data.aws_iam_policy_document.kb_trust[0].json
}

resource "aws_iam_role_policy" "kb" {
  count  = local.kb_enabled ? 1 : 0
  name   = "least-privilege"
  role   = aws_iam_role.kb[0].id
  policy = data.aws_iam_policy_document.kb[0].json
}

resource "aws_bedrockagent_knowledge_base" "runbooks" {
  count    = local.kb_enabled ? 1 : 0
  name     = "${local.name}-runbooks"
  role_arn = aws_iam_role.kb[0].arn

  knowledge_base_configuration {
    type = "VECTOR"
    vector_knowledge_base_configuration {
      embedding_model_arn = local.embedding_model_arn
    }
  }

  storage_configuration {
    type = "S3_VECTORS"
    s3_vectors_configuration {
      index_arn = aws_s3vectors_index.runbooks[0].index_arn
    }
  }

  # The role policy must exist before Bedrock validates access to the index.
  depends_on = [aws_iam_role_policy.kb]
}

resource "aws_bedrockagent_data_source" "runbooks" {
  count                = local.kb_enabled ? 1 : 0
  knowledge_base_id    = aws_bedrockagent_knowledge_base.runbooks[0].id
  name                 = "${local.name}-runbooks-s3"
  data_deletion_policy = "DELETE" # vectors go away with the stack; the lab is ephemeral

  data_source_configuration {
    type = "S3"
    s3_configuration {
      bucket_arn = aws_s3_bucket.runbooks.arn
    }
  }
}
