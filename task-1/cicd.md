# CI/CD flow (design only, not run against AWS)

```mermaid
flowchart LR
  C["Commit to main"] --> T["Tests"]
  T -->|"pass"| B["Build once, push to ECR, record digest"]
  T -->|"fail"| X["Stop"]
  B --> S["Deploy digest to staging"]
  S --> SH{"Staging healthy?"}
  SH -->|"no"| SR["Roll back staging, stop"]
  SH -->|"yes"| A["Manual approval"]
  A --> SAVE["Save current production task definition"]
  SAVE --> P["Deploy same digest to production"]
  P --> H{"Stable, new version, health check OK?"}
  H -->|"yes: success path"| OK["Release complete"]
  H -->|"no: rollback path"| RB["Restore saved task definition with known image"]
  RB --> V["Wait until stable, mark run failed, alert team"]
```

- Staging and production run the **same image digest**, so what was tested is what ships.
- ECR tags are immutable. `latest` is never used.
- Database changes must be backward compatible (add first, remove in a later release), because rolling back the image does not roll back the schema.
- Do not release between 08:00 and 10:00 on opening day.
