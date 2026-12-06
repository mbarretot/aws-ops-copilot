"""SigV4 signing for the AgentCore Gateway (authorizer AWS_IAM).

The Gateway checks a SigV4 signature for service `bedrock-agentcore`; the caller needs
`bedrock-agentcore:InvokeGateway` on the gateway ARN (infra/runtime.tf). Credentials come
from the default boto3 chain (the Runtime role in AWS) and are never logged.
"""
import os
import re
from urllib.parse import urlparse

import boto3
import httpx
from botocore.auth import SigV4Auth as _BotoSigV4
from botocore.awsrequest import AWSRequest

SERVICE = "bedrock-agentcore"
_GATEWAY_HOST = re.compile(r"^[a-z0-9-]+\.gateway\.bedrock-agentcore\.([a-z0-9-]+)\.amazonaws\.com$")


class SigV4Auth(httpx.Auth):
    requires_request_body = True  # the payload hash covers POST bodies

    def __init__(self, region: str):
        self.region = region
        self._session = boto3.Session()
        if self._session.get_credentials() is None:
            raise RuntimeError("SigV4 requested but no AWS credentials were found in the default credential chain")

    def auth_flow(self, request):
        creds = self._session.get_credentials().get_frozen_credentials()  # refreshes role credentials
        # Sign only host (implied), content-type and x-amz-*; proxies may rewrite the other headers.
        headers = {k: v for k, v in request.headers.items() if k.lower() == "content-type"}
        aws = AWSRequest(method=request.method, url=str(request.url), data=request.content, headers=headers)
        _BotoSigV4(creds, SERVICE, self.region).add_auth(aws)
        for k in ("Authorization", "X-Amz-Date", "X-Amz-Security-Token"):
            if k in aws.headers:
                request.headers[k] = aws.headers[k]
        yield request


def auth_for(url: str) -> SigV4Auth | None:
    """Signed for Gateway URLs or MCP_AUTH=sigv4; MCP_AUTH=none forces unsigned."""
    flag = os.environ.get("MCP_AUTH", "").lower()
    host = urlparse(url).hostname or ""
    match = _GATEWAY_HOST.match(host)
    if flag == "none" or not (match or flag == "sigv4"):
        return None
    region = match.group(1) if match else os.environ.get("AWS_REGION") or os.environ.get("AWS_DEFAULT_REGION")
    if not region:
        raise RuntimeError("MCP_AUTH=sigv4 needs AWS_REGION or AWS_DEFAULT_REGION")
    return SigV4Auth(region)
