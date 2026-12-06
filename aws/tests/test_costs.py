import pytest

from opscopilot.tools import costs

RESULT = {
    "ResultsByTime": [
        {
            "TimePeriod": {"Start": "2026-12-01", "End": "2026-12-02"},
            "Groups": [
                {"Keys": ["Amazon S3"], "Metrics": {"UnblendedCost": {"Amount": "1.5", "Unit": "USD"}}},
                {"Keys": ["AWS Lambda"], "Metrics": {"UnblendedCost": {"Amount": "0.25", "Unit": "USD"}}},
            ],
        }
    ]
}


@pytest.fixture
def ce(stubbed_client, monkeypatch):
    client, stub = stubbed_client("ce")
    monkeypatch.setattr(costs, "_ce", lambda: client)
    with stub:
        yield stub
    stub.assert_no_pending_responses()


def test_cost_by_service_ok(ce):
    ce.add_response(
        "get_cost_and_usage",
        RESULT,
        {
            "TimePeriod": {"Start": "2026-12-01", "End": "2026-12-02"},
            "Granularity": "DAILY",
            "Metrics": ["UnblendedCost"],
            "GroupBy": [{"Type": "DIMENSION", "Key": "SERVICE"}],
        },
    )
    out = costs.get_cost_by_service("2026-12-01", "2026-12-02")
    assert out["period"] == {"start": "2026-12-01", "end": "2026-12-02"}
    assert out["services"] == [
        {"service": "Amazon S3", "amount": 1.5, "unit": "USD"},
        {"service": "AWS Lambda", "amount": 0.25, "unit": "USD"},
    ]
    assert out["total"] == 1.75
    assert out["source"] == "aws-cost-explorer:get_cost_and_usage:2026-12-01..2026-12-02:DAILY"


def test_cost_by_service_paginates_with_cap(ce):
    for token in ("t1", "t2", "t3"):
        ce.add_response("get_cost_and_usage", {**RESULT, "NextPageToken": token})
    out = costs.get_cost_by_service("2026-12-01", "2026-12-02")
    assert out["truncated"] is True
    assert out["pages"] == costs.MAX_PAGES == 3


@pytest.mark.parametrize(
    "start,end,gran",
    [
        ("2026/12/01", "2026-12-02", "DAILY"),
        ("2026-12-02", "2026-12-02", "DAILY"),
        ("2026-12-03", "2026-12-02", "DAILY"),
        ("2026-01-01", "2026-12-02", "DAILY"),  # > 93 days
        ("2026-12-01", "2026-12-02", "HOURLY"),
        ("2026-12-01", 5, "DAILY"),
    ],
)
def test_cost_by_service_rejects_bad_input(start, end, gran):
    with pytest.raises(ValueError):
        costs.get_cost_by_service(start, end, gran)


def test_cost_by_service_hides_aws_error(ce):
    ce.add_client_error(
        "get_cost_and_usage", "AccessDeniedException", "User arn:aws:iam::123456789012:user/x not allowed"
    )
    with pytest.raises(costs.ToolError) as exc:
        costs.get_cost_by_service("2026-12-01", "2026-12-02")
    assert "123456789012" not in str(exc.value)
    assert "AccessDeniedException" in str(exc.value)


def test_anomalies_ok(ce):
    ce.add_response("get_anomaly_monitors", {"AnomalyMonitors": [{"MonitorArn": "arn:m", "MonitorName": "m", "MonitorType": "DIMENSIONAL"}]})
    ce.add_response(
        "get_anomalies",
        {
            "Anomalies": [
                {
                    "AnomalyId": "a1", "MonitorArn": "arn:m",
                    "AnomalyStartDate": "2026-12-01",
                    "AnomalyEndDate": "2026-12-02",
                    "AnomalyScore": {"MaxScore": 80.0, "CurrentScore": 70.0},
                    "Impact": {"MaxImpact": 12.5, "TotalImpact": 20.0},
                    "RootCauses": [{"Service": "Amazon EC2", "Region": "us-east-1", "LinkedAccount": "123456789012"}],
                }
            ]
        },
        {"DateInterval": {"StartDate": "2026-12-01", "EndDate": "2026-12-05"}, "MonitorArn": "arn:m"},
    )
    out = costs.get_cost_anomalies("2026-12-01", "2026-12-05")
    assert out["anomalies"] == [
        {"id": "a1", "start": "2026-12-01", "end": "2026-12-02", "total_impact": 20.0, "max_score": 80.0, "services": ["Amazon EC2"]}
    ]
    assert "123456789012" not in str(out)
    assert out["source"] == "aws-cost-explorer:get_anomalies:2026-12-01..2026-12-05"


def test_anomalies_no_monitor(ce):
    ce.add_response("get_anomaly_monitors", {"AnomalyMonitors": []})
    out = costs.get_cost_anomalies("2026-12-01", "2026-12-05")
    assert out["anomalies"] == []
    assert "no anomaly monitor" in out["note"]


def test_anomalies_rejects_bad_input():
    with pytest.raises(ValueError):
        costs.get_cost_anomalies("2026-12-05", "2026-12-01")
