"""Read-only Cost Explorer tools (ADR-0003). Each Cost Explorer page costs money, so pages are capped."""
from ._common import ToolError, date_range, make_client, safe_call

MAX_PAGES = 3
MAX_DAYS = 93
GRANULARITIES = ("DAILY", "MONTHLY")

__all__ = ["ToolError", "get_cost_by_service", "get_cost_anomalies"]


def _ce():
    return make_client("ce")


def get_cost_by_service(start: str, end: str, granularity: str = "DAILY") -> dict:
    """Unblended cost grouped by AWS service.

    Args:
        start: first day, ISO date YYYY-MM-DD (inclusive).
        end: last day, ISO date YYYY-MM-DD (exclusive); max 93 days after start.
        granularity: DAILY or MONTHLY.
    Returns period, per-service amounts, total and a `source` string to cite.
    """
    start, end = date_range(start, end, MAX_DAYS)
    if granularity not in GRANULARITIES:
        raise ValueError(f"granularity must be one of {GRANULARITIES}")
    ce = _ce()
    kwargs = {
        "TimePeriod": {"Start": start, "End": end},
        "Granularity": granularity,
        "Metrics": ["UnblendedCost"],
        "GroupBy": [{"Type": "DIMENSION", "Key": "SERVICE"}],
    }
    totals: dict[str, float] = {}
    unit, pages, truncated = "USD", 0, False
    while True:
        resp = safe_call(ce.get_cost_and_usage, **kwargs)
        pages += 1
        for bucket in resp.get("ResultsByTime", []):
            for group in bucket.get("Groups", []):
                m = group["Metrics"]["UnblendedCost"]
                unit = m.get("Unit", unit)
                totals[group["Keys"][0]] = totals.get(group["Keys"][0], 0.0) + float(m["Amount"])
        token = resp.get("NextPageToken")
        if not token:
            break
        if pages >= MAX_PAGES:
            truncated = True
            break
        kwargs["NextPageToken"] = token
    services = [{"service": k, "amount": round(v, 4), "unit": unit} for k, v in totals.items()]
    return {
        "period": {"start": start, "end": end},
        "granularity": granularity,
        "services": sorted(services, key=lambda s: -s["amount"]),
        "total": round(sum(totals.values()), 4),
        "pages": pages,
        "truncated": truncated,
        "source": f"aws-cost-explorer:get_cost_and_usage:{start}..{end}:{granularity}",
    }


def get_cost_anomalies(start: str, end: str) -> dict:
    """Cost anomalies detected by AWS Cost Anomaly Detection monitors.

    Args:
        start: first day, ISO date YYYY-MM-DD.
        end: last day, ISO date YYYY-MM-DD; max 93 days after start.
    Returns anomalies (id, dates, impact, services) and a `source` string to cite.
    """
    start, end = date_range(start, end, MAX_DAYS)
    ce = _ce()
    source = f"aws-cost-explorer:get_anomalies:{start}..{end}"
    monitors = safe_call(ce.get_anomaly_monitors, MaxResults=10).get("AnomalyMonitors", [])
    out = {"period": {"start": start, "end": end}, "anomalies": [], "source": source}
    if not monitors:
        out["note"] = "no anomaly monitor configured"
        return out
    for mon in monitors:
        resp = safe_call(
            ce.get_anomalies, DateInterval={"StartDate": start, "EndDate": end}, MonitorArn=mon["MonitorArn"]
        )
        for a in resp.get("Anomalies", []):
            out["anomalies"].append(
                {
                    "id": a["AnomalyId"],
                    "start": a.get("AnomalyStartDate"),
                    "end": a.get("AnomalyEndDate"),
                    "total_impact": a.get("Impact", {}).get("TotalImpact"),
                    "max_score": a.get("AnomalyScore", {}).get("MaxScore"),
                    "services": sorted({c["Service"] for c in a.get("RootCauses", []) if "Service" in c}),
                }
            )
    return out
