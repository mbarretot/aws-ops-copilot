"""Shared helpers for the read-only tools."""
import os
from datetime import date

import boto3
from botocore.exceptions import BotoCoreError, ClientError


class ToolError(Exception):
    """Safe-to-show failure: never carries raw AWS messages (they can contain account ids)."""


def make_client(service: str):
    # AWS_ENDPOINT_URL points the client at Floci locally; unset means real AWS.
    return boto3.client(
        service,
        region_name=os.environ.get("AWS_DEFAULT_REGION", "us-east-1"),
        endpoint_url=os.environ.get("AWS_ENDPOINT_URL") or None,
    )


def parse_date(name: str, value) -> date:
    if not isinstance(value, str) or len(value) != 10:
        raise ValueError(f"{name} must be an ISO date string (YYYY-MM-DD)")
    try:
        return date.fromisoformat(value)
    except ValueError:
        raise ValueError(f"{name} must be an ISO date (YYYY-MM-DD)") from None


def date_range(start, end, max_days: int) -> tuple[str, str]:
    s, e = parse_date("start", start), parse_date("end", end)
    if not s < e:
        raise ValueError("start must be before end")
    if (e - s).days > max_days:
        raise ValueError(f"range too large: max {max_days} days")
    return s.isoformat(), e.isoformat()


def safe_call(fn, **kwargs):
    try:
        return fn(**kwargs)
    except ClientError as err:
        code = err.response.get("Error", {}).get("Code", "Unknown")
        raise ToolError(f"AWS call failed: {code}") from None
    except BotoCoreError as err:
        raise ToolError(f"AWS call failed: {type(err).__name__}") from None
