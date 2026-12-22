# Deployment architecture (region ap-south-1, two AZs)

```mermaid
flowchart TB
  U["Student browser"] -->|"1. DNS lookup"| R53["Route 53 alias record"]
  U -->|"2. HTTPS 443"| ALB
  subgraph VPC["VPC 10.0.0.0/16"]
    IGW["Internet Gateway"]
    subgraph PUB["Public subnets: 10.0.0.0/24 (AZ-a), 10.0.1.0/24 (AZ-b)"]
      ALB["ALB with ACM certificate"]
      NATA["NAT Gateway AZ-a"]
      NATB["NAT Gateway AZ-b"]
    end
    subgraph APP["Private app subnets: 10.0.10.0/24 (AZ-a), 10.0.11.0/24 (AZ-b)"]
      TA["ECS Fargate tasks AZ-a, port 8080"]
      TB["ECS Fargate tasks AZ-b, port 8080"]
    end
    subgraph DATA["Private DB subnets: 10.0.20.0/24 (AZ-a), 10.0.21.0/24 (AZ-b)"]
      PX["RDS Proxy (both AZs)"]
      P[("RDS PostgreSQL primary")]
      S[("Standby in other AZ")]
    end
  end
  IGW --- ALB
  ALB -->|"3. HTTP 8080"| TA
  ALB -->|"3. HTTP 8080"| TB
  TA -->|"4. TLS 5432"| PX
  TB -->|"4. TLS 5432"| PX
  PX -->|"5. TLS 5432"| P
  P -.->|"synchronous replication"| S
  TA -->|"outbound 443"| NATA
  TB -->|"outbound 443"| NATB
  NATA --> IGW
  NATB --> IGW
```

## Routes

| Subnets | Route |
|---|---|
| Public | VPC CIDR local; 0.0.0.0/0 to Internet Gateway |
| App AZ-a / AZ-b | local; 0.0.0.0/0 to the NAT Gateway **in the same AZ**; S3 gateway endpoint |
| DB | local only (no internet route) |

## Security groups

| Group | Inbound | Source |
|---|---|---|
| sg-alb | 443, 80 (redirects to 443) | 0.0.0.0/0 |
| sg-app | 8080 | sg-alb |
| sg-proxy | 5432 | sg-app |
| sg-db | 5432 | sg-proxy |

Outbound: sg-alb to sg-app:8080; sg-app to sg-proxy:5432 and 443; sg-proxy to sg-db:5432.

## Scaling

**Assumption, to be load tested:** one task (1 vCPU, 2 GB) safely handles 40 requests/s.

| Time (IST) | Min / max tasks | Why |
|---|---|---|
| Normal | 2 / 6 | 20 req/s, one task per AZ |
| 08:40 to 10:00 on opening day | 10 / 20 | 5 per AZ, so one AZ alone covers 200 req/s |

A scheduled scaling action raises the minimum before 09:00. Target tracking on `ALBRequestCountPerTarget` covers surprises (target 1200 per minute = 20 req/s per task). Check 10 healthy targets at 08:50. Confirm Fargate quotas and RDS size with the load test.

## IAM (least privilege)

- **Task execution role:** pull this ECR repository, write its log group, read the one DB secret.
- **Task role:** only X-Ray write permissions. No admin rights.
- **RDS Proxy role:** read the DB secret.
- **CI role:** assumed through GitHub OIDC (no stored AWS keys), restricted to this repository; may push to ECR, update these ECS services and pass only the two ECS roles.

## Cost trade-off
Two NAT Gateways cost about twice as much as one in hourly charges. I keep two because a single NAT would make both zones depend on one AZ.

## Weakest point
An RDS Multi-AZ failover typically takes 60 to 120 seconds. Writes fail during it, and at 200 req/s that can break the 1% 5xx target. Clients should retry with backoff (safe because of the unique constraint). If the test shows this is too slow, evaluate an RDS Multi-AZ DB cluster.
