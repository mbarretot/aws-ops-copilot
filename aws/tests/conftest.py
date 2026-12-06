"""Safety net: no test can reach real AWS/Bedrock.

- dummy credentials, no profile, unroutable endpoint for anything not stubbed
- any socket connect to a non-loopback host fails the test
"""
import socket

import boto3
import pytest

_real_connect = socket.socket.connect


def _guarded_connect(self, address):
    host = address[0] if isinstance(address, tuple) else address
    if isinstance(host, str) and host not in ("127.0.0.1", "::1", "localhost") and not host.startswith("/"):
        raise AssertionError(f"test attempted a real network connection to {host!r}")
    return _real_connect(self, address)


@pytest.fixture(autouse=True)
def _no_real_aws(monkeypatch):
    for var in ("AWS_PROFILE", "AWS_SESSION_TOKEN", "AWS_ENDPOINT_URL", "KNOWLEDGE_BASE_ID", "MODEL_ID"):
        monkeypatch.delenv(var, raising=False)
    monkeypatch.setenv("AWS_ACCESS_KEY_ID", "test")
    monkeypatch.setenv("AWS_SECRET_ACCESS_KEY", "test")
    monkeypatch.setenv("AWS_DEFAULT_REGION", "us-east-1")
    monkeypatch.setenv("AWS_EC2_METADATA_DISABLED", "true")
    monkeypatch.setattr(socket.socket, "connect", _guarded_connect)


@pytest.fixture
def stubbed_client():
    """Build a real boto3 client (dummy creds) wrapped in a Stubber."""
    from botocore.stub import Stubber

    def make(service: str):
        client = boto3.client(service, region_name="us-east-1", endpoint_url="http://127.0.0.1:9")
        return client, Stubber(client)

    return make
