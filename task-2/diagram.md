# Flow diagram

## Current (the retry loop)

```mermaid
flowchart LR
  P["Order system (assumed producer)"] --> Q["SQS queue"]
  Q --> L["Lambda, concurrency 100"]
  L -->|"1 call per message"| API["Partner API, limit 50/s"]
  API -->|"HTTP 429"| L
  L -->|"sends a new copy at once, returns success"| Q
  Q -.->|"ASSUMPTION: path into DLQ is unverified"| D["DLQ (61)"]
```

## Proposed

```mermaid
flowchart LR
  Q["SQS queue"] --> L["Lambda, max concurrency 45"]
  L --> I[("DynamoDB idempotency record")]
  L --> API["Partner API, limit 50/s"]
  API -->|"200"| OK["Mark SENT, delete message"]
  API -->|"429 or 5xx"| F["Report failed item, delay with backoff and jitter"]
  F --> Q
  Q -->|"after maxReceiveCount"| D["DLQ"]
  D -->|"inspect, then slow redrive"| Q
  Q -. "oldest age" .-> CW["CloudWatch alarms"]
  D -. "new messages" .-> CW
  L -. "429 count" .-> CW
  CW --> SNS["SNS / paging tool"] --> ON["On-call engineer"]
```

Alert delivery through SNS or a paging tool is an assumption; no current alert path was described.
