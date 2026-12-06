# Phase 2b managed plane on Floci. Never remove use_floci.
variables {
  use_floci = true
}

run "managed_plane_plan" {
  command = plan

  # Floci gaps: no Knowledge Bases and no S3 Vectors Get/List by ARN, so these resources are skipped.
  assert {
    condition     = length(aws_s3vectors_vector_bucket.runbooks) == 0 && length(aws_s3vectors_index.runbooks) == 0
    error_message = "S3 Vectors bucket and index must be skipped on Floci."
  }
  assert {
    condition     = length(aws_bedrockagent_knowledge_base.runbooks) == 0 && length(aws_bedrockagent_data_source.runbooks) == 0 && length(aws_iam_role.kb) == 0
    error_message = "KB, data source and KB role must be skipped on Floci."
  }
  assert {
    condition     = toset(keys(aws_lambda_function.tool)) == toset(["costs", "runbooks"])
    error_message = "Exactly two tool Lambdas (read-only, no Action or telemetry Lambda)."
  }
  assert {
    condition     = aws_lambda_function.tool["costs"].handler == "opscopilot.lambda_handlers.costs_handler" && aws_lambda_function.tool["runbooks"].handler == "opscopilot.lambda_handlers.runbooks_handler"
    error_message = "Handlers must be the Gateway entrypoints."
  }
  assert {
    condition     = aws_bedrockagentcore_gateway.main.authorizer_type == "AWS_IAM" && aws_bedrockagentcore_gateway.main.protocol_type == "MCP"
    error_message = "Gateway must be MCP with AWS_IAM authorizer."
  }
  # Floci gap: gateway target deletion never completes, so targets are skipped (see gateway.tf).
  assert {
    condition     = length(aws_bedrockagentcore_gateway_target.tool) == 0
    error_message = "Gateway targets must be skipped on Floci."
  }
  assert {
    condition     = aws_ecr_repository.agent.force_delete && aws_ecr_repository.agent.image_tag_mutability == "MUTABLE" && one(aws_ecr_repository.agent.image_scanning_configuration).scan_on_push
    error_message = "ECR: scan on push, mutable tags, force_delete for the ephemeral lab."
  }
  assert {
    condition     = length(aws_bedrockagentcore_agent_runtime.agent) == 0
    error_message = "Runtime must not be created while agent_image_uri is empty."
  }
}

run "apply_managed_plane_on_floci" {
  command = apply

  variables {
    agent_image_uri = "000000000000.dkr.ecr.us-east-1.amazonaws.com/opscopilot-agent:dummy" # dummy: nothing is pulled
  }

  assert {
    condition     = length(aws_bedrockagentcore_agent_runtime.agent) == 1
    error_message = "Runtime must be created when agent_image_uri is set."
  }
  assert {
    condition     = output.gateway_url != null && output.gateway_url != ""
    error_message = "Gateway URL output is required."
  }
  assert {
    condition     = alltrue([for f in aws_lambda_function.tool : f.runtime == "python3.12" && f.memory_size <= 256 && f.timeout <= 30 && f.reserved_concurrent_executions == var.lambda_reserved_concurrency && length(f.vpc_config) == 0 && one(f.tracing_config).mode == "PassThrough"])
    error_message = "Tool Lambdas: python3.12, small, reserved concurrency, outside the VPC, X-Ray off (PassThrough)."
  }
  assert {
    condition     = aws_lambda_function.tool["runbooks"].environment[0].variables["KNOWLEDGE_BASE_ID"] != ""
    error_message = "Runbooks tool needs KNOWLEDGE_BASE_ID."
  }
}
