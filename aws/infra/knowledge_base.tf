locals {
  embedding_model_arn = "arn:aws:bedrock:${var.region}::foundation-model/${var.embedding_model_id}"
  kb_enabled          = !var.use_floci
}

resource "aws_s3vectors_vector_bucket" "runbooks" {
  count              = local.kb_enabled ? 1 : 0
  vector_bucket_name = "${local.name}-vectors-${local.account_id}"
  force_destroy      = true
}

resource "aws_s3vectors_index" "runbooks" {
  count              = local.kb_enabled ? 1 : 0
  vector_bucket_name = aws_s3vectors_vector_bucket.runbooks[0].vector_bucket_name
  index_name         = "${local.name}-runbooks"
  data_type          = "float32"
  dimension          = 1024
  distance_metric    = "cosine"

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
      values   = ["arn:aws:bedrock:${var.region}:${local.account_id}:knowledge-base/*"]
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

  depends_on = [aws_iam_role_policy.kb]
}

resource "aws_bedrockagent_data_source" "runbooks" {
  count                = local.kb_enabled ? 1 : 0
  knowledge_base_id    = aws_bedrockagent_knowledge_base.runbooks[0].id
  name                 = "${local.name}-runbooks-s3"
  data_deletion_policy = "DELETE"

  data_source_configuration {
    type = "S3"
    s3_configuration {
      bucket_arn = aws_s3_bucket.runbooks.arn
    }
  }
}
