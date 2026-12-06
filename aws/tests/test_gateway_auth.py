import http.server
import threading

import httpx
import pytest

from opscopilot import app as app_mod
from opscopilot import gateway_auth

GW = "https://gw-abc123.gateway.bedrock-agentcore.eu-west-1.amazonaws.com/mcp"


def sign(request):
    auth = gateway_auth.SigV4Auth(region="eu-west-1")
    return next(auth.sync_auth_flow(request))


def test_signs_with_service_region_and_dummy_credentials():
    req = sign(httpx.Request("POST", GW, content=b'{"jsonrpc":"2.0"}'))
    auth = req.headers["authorization"]
    assert auth.startswith("AWS4-HMAC-SHA256 Credential=test/")
    assert "/eu-west-1/bedrock-agentcore/aws4_request" in auth
    assert "SignedHeaders=" in auth and "host" in auth and "x-amz-date" in auth
    assert "x-amz-date" in req.headers


def test_signature_depends_on_body_and_streaming_get_is_signed():
    a = sign(httpx.Request("POST", GW, content=b"one")).headers["authorization"]
    b = sign(httpx.Request("POST", GW, content=b"two")).headers["authorization"]
    assert a.split("Signature=")[1] != b.split("Signature=")[1]
    assert sign(httpx.Request("GET", GW)).headers["authorization"].startswith("AWS4-HMAC-SHA256")


def test_session_token_is_signed(monkeypatch):
    monkeypatch.setenv("AWS_SESSION_TOKEN", "tok")
    req = sign(httpx.Request("POST", GW, content=b"x"))
    assert req.headers["x-amz-security-token"] == "tok"


def test_missing_credentials_clear_error(monkeypatch):
    monkeypatch.delenv("AWS_ACCESS_KEY_ID")
    monkeypatch.delenv("AWS_SECRET_ACCESS_KEY")
    monkeypatch.setenv("AWS_CONFIG_FILE", "/nonexistent")  # hermetic: ignore the developer's ~/.aws
    monkeypatch.setenv("AWS_SHARED_CREDENTIALS_FILE", "/nonexistent")
    with pytest.raises(RuntimeError, match="no AWS credentials") as exc:
        gateway_auth.SigV4Auth(region="eu-west-1")
    assert "test" not in str(exc.value).replace("no AWS credentials", "")


@pytest.mark.parametrize("url,flag,expected", [
    (GW, None, True),
    ("http://localhost:8000/mcp", None, False),
    ("https://evil.example.com/x.gateway.bedrock-agentcore.us-east-1.amazonaws.com.attacker.io/mcp", None, False),
    ("http://localhost:8000/mcp", "sigv4", True),
    (GW, "none", False),
])
def test_auth_choice(url, flag, expected, monkeypatch):
    if flag:
        monkeypatch.setenv("MCP_AUTH", flag)
    auth = gateway_auth.auth_for(url)
    assert isinstance(auth, gateway_auth.SigV4Auth) is expected


def test_app_passes_auth_to_streamable_client(monkeypatch):
    seen = {}
    monkeypatch.setattr(app_mod, "streamablehttp_client", lambda url, **kw: seen.update(url=url, **kw) or "transport")
    assert app_mod.mcp_transport(GW) == "transport"
    assert isinstance(seen["auth"], gateway_auth.SigV4Auth)
    app_mod.mcp_transport("http://localhost:8000/mcp")
    assert seen["auth"] is None


def test_signed_request_reaches_loopback_server_with_authorization_header(monkeypatch):
    got = {}

    class H(http.server.BaseHTTPRequestHandler):
        def do_POST(self):
            got["auth"] = self.headers["Authorization"]
            got["body"] = self.rfile.read(int(self.headers["Content-Length"]))
            self.send_response(200)
            self.end_headers()

        def log_message(self, *a):
            pass

    srv = http.server.HTTPServer(("127.0.0.1", 0), H)
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    monkeypatch.setenv("MCP_AUTH", "sigv4")
    try:
        url = f"http://127.0.0.1:{srv.server_port}/mcp"
        with httpx.Client(auth=gateway_auth.auth_for(url)) as c:
            c.post(url, content=b"payload")
    finally:
        srv.shutdown()
    assert got["body"] == b"payload"
    assert got["auth"].startswith("AWS4-HMAC-SHA256 Credential=test/")
