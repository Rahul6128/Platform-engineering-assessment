# Monitoring plan

| Target / signal | Metric | Alarm (threshold, window) | First action |
|---|---|---|---|
| p95 latency < 800 ms | ALB `TargetResponseTime` p95 (seconds) | > 0.8 for 3 of 5 one-minute points | Check task CPU, DB time and recent release |
| 5xx < 1% | (`HTTPCode_Target_5XX_Count` + `HTTPCode_ELB_5XX_Count`) / `RequestCount` | > 1% for 3 of 5 one-minute points | Check unhealthy tasks and errors; roll back if it began after a release |
| AZ capacity | `HealthyHostCount` per AZ | < 5 for 2 minutes during the event | Check ECS events, add tasks in healthy AZ |
| Database | RDS `CPUUtilization`, `DatabaseConnections`; Proxy `ClientConnections` | CPU > 80% for 5 minutes | Performance Insights, find slow query |

## Following one request
The API reads the ALB header `X-Amzn-Trace-Id`, returns it to the client, adds it to every log line and uses it for X-Ray tracing.

```json
{"trace_id":"Root=1-abc...","route":"POST /applications","status":201,"total_ms":640,"db_ms":510,"task":"a1b2"}
```

CloudWatch Logs Insights (PSEUDO values):

```
fields @timestamp, route, status, total_ms, db_ms, task
| filter trace_id = "Root=1-abc..."
| sort @timestamp asc
```

Never log names, emails, phone numbers, student IDs, résumés, tokens or request bodies. If correlation per student is needed, log a keyed hash (HMAC).
