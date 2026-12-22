# Runbook: delivery notifications delayed (partner returns 429)

## Impact (observed)
- Oldest message: 8 s → 146 s → 410 s → 530 s. Target < 120 s; now 4.4× over and still rising (+120 s in the last 5 min).
- Sent fell from 30/s to 21/s while 35/s arrive: backlog grows about 14/s. 429s are 68/s. DLQ: 61.
- Rough estimate: over 15,000 messages queued since 14:05 (from 4 samples; confirm with `ApproximateNumberOfMessagesVisible`).

## Hypothesis (not proven)
Concurrency 100 exceeds the 50/s limit, and the handler's instant re-send creates a retry storm.

**Oddities to resolve:** 20 workers at 1 s each cannot send 30/s, so duration, batch size or concurrency data is wrong. New copies reset the receive count, so how did 61 reach the DLQ? New copies also reset age, so real delay may exceed 530 s.

## Two checks that could disprove it
1. Retries per business ID (assumes this log field). If attempts are about 1, there is no retry loop.
```
fields @timestamp, notification_id
| filter status = 429
| stats count(*) as attempts, min(@timestamp), max(@timestamp) by notification_id
| sort attempts desc
| limit 20
```
2. Compare partner calls per second with their limit and `Retry-After` headers. If 429s occur while we call well below 50/s, the partner lowered or shares the limit.

## First 15 minutes
| Minute | Action |
|---|---|
| 0–3 | Declare incident. Page service owner (approver) and Lambda developer. Pause rollouts. |
| 3–5 | Record current settings and metrics. Do **not** purge or redrive. |
| 5–10 | With owner approval, cap the SQS event source (reversible):<br>`aws lambda update-event-source-mapping --uuid $UUID --scaling-config MaximumConcurrency=45` |
| 10–15 | Watch 429/s and Sent/s. Developer prepares the retry fix. Contact partner. Update stakeholders. |

Assumes batch size 1 and about 1 s per call. Fast 429s can still exceed 45 calls/s, so lower the cap if needed.

**Would reverting to 20 workers drain it? No.** 20/s is below the 35/s arriving, so backlog grows about 15/s. At 45 successful/s it drains about 10/s: 15,000 messages need about 25 minutes.

## Safe retry, duplicates, DLQ (code change needs review and approval)
- Stop sending copies. Return the message in `batchItemFailures` (enable `ReportBatchItemFailures`); set its visibility timeout with exponential backoff and jitter. Set `maxReceiveCount` high enough (e.g. 8).
- Before sending, conditionally write `notification_id` to DynamoDB (IN_PROGRESS with expiry, then SENT). Pass it as the partner's idempotency key if supported; otherwise a crash after send can still duplicate.
- Sample the DLQ without deleting. Group by cause, remove already sent IDs, fix the cause, then redrive at 5/s while watching.

## Dashboard and alerts
Dashboard: oldest age, visible and in-flight messages, incoming/sent per second, 429/s, DLQ depth, Lambda concurrency and duration.
1. Oldest age > 120 s for 3 min: page on-call, open this runbook.
2. DLQ visible messages > 0 (new incident) or increasing for 5 min: page, inspect before replay.

## Recovered when, for 15 minutes
Oldest age < 120 s, 429 < 1/s, queue near baseline, DLQ not growing, no duplicate sends found, and all DLQ items accounted for.
