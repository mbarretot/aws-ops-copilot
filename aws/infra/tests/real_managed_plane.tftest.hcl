# Real-AWS paths of the managed plane (Knowledge Base, runtime role) checked with a MOCKED
# provider: no credentials, no network, no AWS call of any kind.
# Applied (not just planned) against mocks, because policy documents depend on resource ARNs.
mock_provider "aws" {
  # Computed ARNs must parse as ARNs for the provider's plan-time validation.
  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::123456789012:role/mock" }
  }
  mock_resource "aws_s3vectors_index" {
    defaults = { index_arn = "arn:aws:s3vectors:us-east-1:123456789012:bucket/mock/index/mock" }
  }
  mock_resource "aws_s3_bucket" {
    defaults = { arn = "arn:aws:s3:::mock" }
  }
  mock_resource "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:123456789012:key/00000000-0000-0000-0000-000000000000" }
  }
  mock_resource "aws_lambda_function" {
    defaults = { arn = "arn:aws:lambda:us-east-1:123456789012:function:mock" }
  }
  mock_resource "aws_bedrockagent_knowledge_base" {
    defaults = { arn = "arn:aws:bedrock:us-east-1:123456789012:knowledge-base/KB12345678", id = "KB12345678" }
  }
  mock_resource "aws_bedrockagentcore_gateway" {
    defaults = { gateway_arn = "arn:aws:bedrock-agentcore:us-east-1:123456789012:gateway/mock", gateway_url = "https://mock.gateway.bedrock-agentcore.us-east-1.amazonaws.com/mcp" }
  }
  mock_resource "aws_ecr_repository" {
    defaults = { arn = "arn:aws:ecr:us-east-1:123456789012:repository/mock" }
  }

  mock_data "aws_iam_policy_document" {
    defaults = { json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" }
  }
}

mock_provider "archive" {}

override_data {
  target = data.aws_caller_identity.current
  values = { account_id = "123456789012" }
}

variables {
  use_floci        = false
  agent_image_uri  = "123456789012.dkr.ecr.us-east-1.amazonaws.com/opscopilot-agent:v1"
  budget_limit_usd = 3
  alert_email      = "ops@example.com"
}

run "knowledge_base_on_s3_vectors" {
  command = apply

  # Titan Text Embeddings v2 = 1024 float32 dimensions, cosine. KB text/metadata keys must stay non-filterable.
  assert {
    condition     = one(aws_s3vectors_index.runbooks).dimension == 1024 && one(aws_s3vectors_index.runbooks).distance_metric == "cosine" && one(aws_s3vectors_index.runbooks).data_type == "float32"
    error_message = "Vector index must be 1024-d float32 cosine."
  }
  assert {
    condition     = toset(one(one(aws_s3vectors_index.runbooks).metadata_configuration).non_filterable_metadata_keys) == toset(["AMAZON_BEDROCK_TEXT", "AMAZON_BEDROCK_METADATA"])
    error_message = "KB text and metadata keys must be non-filterable."
  }

  assert {
    condition     = one(aws_bedrockagent_knowledge_base.runbooks).knowledge_base_configuration[0].vector_knowledge_base_configuration[0].embedding_model_arn == "arn:aws:bedrock:us-east-1::foundation-model/amazon.titan-embed-text-v2:0"
    error_message = "KB must embed with Titan Text Embeddings v2."
  }
  assert {
    condition     = one(aws_bedrockagent_knowledge_base.runbooks).storage_configuration[0].type == "S3_VECTORS" && length(one(aws_bedrockagent_knowledge_base.runbooks).storage_configuration[0].s3_vectors_configuration) == 1
    error_message = "KB storage must be S3 Vectors."
  }
  assert {
    condition     = one(aws_bedrockagent_data_source.runbooks).data_source_configuration[0].type == "S3" && one(aws_bedrockagent_data_source.runbooks).data_deletion_policy == "DELETE"
    error_message = "Data source must be the runbooks bucket, deleted with the stack."
  }
}

run "kb_role_least_privilege" {
  command = apply

  assert {
    condition     = length([for s in data.aws_iam_policy_document.kb[0].statement : s if contains(s.resources, "*")]) == 0
    error_message = "KB role must have no wildcard resources."
  }
  assert {
    condition     = length([for s in data.aws_iam_policy_document.kb[0].statement : s if contains(s.actions, "bedrock:InvokeModel") && s.resources == toset(["arn:aws:bedrock:us-east-1::foundation-model/amazon.titan-embed-text-v2:0"])]) == 1
    error_message = "KB role may invoke only the embedding model."
  }
  assert {
    condition     = length([for s in data.aws_iam_policy_document.kb[0].statement : s if contains(s.actions, "kms:Decrypt")]) == 1
    error_message = "KB role needs kms:Decrypt for the SSE-KMS runbooks bucket."
  }
}

run "runbooks_lambda_role_scoped_to_kb" {
  command = apply

  assert {
    condition     = length([for s in data.aws_iam_policy_document.fn_runbooks.statement : s if contains(s.actions, "bedrock:Retrieve") && !contains(s.resources, "*")]) == 1
    error_message = "bedrock:Retrieve must be scoped to the KB ARN."
  }
  assert {
    condition     = length([for s in data.aws_iam_policy_document.fn_runbooks.statement : s if contains(s.resources, "*")]) == 0
    error_message = "Runbooks tool role must have no wildcard resources."
  }
  assert {
    condition     = aws_lambda_function.tool["runbooks"].role == aws_iam_role.fn_runbooks.arn && aws_lambda_function.tool["costs"].role == aws_iam_role.fn["costos"].arn
    error_message = "Costs tool reuses fn-costos; runbooks tool has its own role."
  }
}

run "gateway_role_invokes_only_the_two_functions" {
  command = apply

  assert {
    condition     = length(data.aws_iam_policy_document.gateway.statement) == 1 && one(data.aws_iam_policy_document.gateway.statement).resources == toset([for f in aws_lambda_function.tool : f.arn]) && length(aws_lambda_function.tool) == 2 && one(data.aws_iam_policy_document.gateway.statement).actions == toset(["lambda:InvokeFunction"])
    error_message = "Gateway role: lambda:InvokeFunction on exactly the two tool functions."
  }
}

run "runtime_role_least_privilege" {
  command = apply

  assert {
    condition     = length(aws_bedrockagentcore_agent_runtime.agent) == 1 && aws_bedrockagentcore_agent_runtime.agent[0].environment_variables["MODEL_ID"] == var.agent_model_id
    error_message = "Runtime must receive MODEL_ID."
  }
  assert {
    condition     = length([for s in data.aws_iam_policy_document.runtime[0].statement : s if contains(s.actions, "bedrock:InvokeModel") && !contains(s.resources, "*")]) == 1
    error_message = "InvokeModel must be scoped to the chosen model."
  }
  assert {
    condition     = length([for s in data.aws_iam_policy_document.runtime[0].statement : s if contains(s.actions, "bedrock-agentcore:InvokeGateway")]) == 1
    error_message = "Runtime must be allowed to call the Gateway (AWS_IAM)."
  }
  assert {
    condition     = length([for s in data.aws_iam_policy_document.runtime[0].statement : s if contains(s.actions, "bedrock-agentcore:InvokeGateway") && s.resources == toset([aws_bedrockagentcore_gateway.main.gateway_arn])]) == 1
    error_message = "InvokeGateway must be scoped to exactly this gateway ARN."
  }
  assert {
    condition     = !contains(flatten([for s in data.aws_iam_policy_document.runtime[0].statement : s.actions]), "bedrock:*")
    error_message = "No service-wide wildcard."
  }
}

run "runtime_off_without_image" {
  command = apply

  variables {
    agent_image_uri = ""
  }

  assert {
    condition     = length(aws_bedrockagentcore_agent_runtime.agent) == 0 && length(aws_iam_role.runtime) == 0
    error_message = "No runtime and no runtime role without an image."
  }
}

# Tool names and argument schemas must match aws/src/opscopilot/mcp_server.py.
run "tool_schemas_match_mcp_server" {
  command = apply

  assert {
    condition     = toset(keys(aws_bedrockagentcore_gateway_target.tool)) == toset(["costs", "runbooks"])
    error_message = "One Gateway target per tool Lambda."
  }
  assert {
    condition     = toset(flatten([for t in aws_bedrockagentcore_gateway_target.tool : [for p in t.target_configuration[0].mcp[0].lambda[0].tool_schema[0].inline_payload : p.name]])) == toset(["get_cost_by_service", "get_cost_anomalies", "search_runbooks"])
    error_message = "Gateway tools must be exactly the three MCP tools."
  }
  assert {
    condition     = toset([for p in aws_bedrockagentcore_gateway_target.tool["runbooks"].target_configuration[0].mcp[0].lambda[0].tool_schema[0].inline_payload[0].input_schema[0].property : p.name if p.required]) == toset(["query"])
    error_message = "search_runbooks requires only query."
  }
  assert {
    condition     = alltrue([for t in aws_bedrockagentcore_gateway_target.tool : t.credential_provider_configuration[0].gateway_iam_role != null])
    error_message = "Lambda targets authenticate with the gateway IAM role."
  }
}
