#!/usr/bin/env bash
# UNTESTED against AWS. Usage: deploy.sh CLUSTER SERVICE IMAGE@DIGEST HEALTH_URL
set -euo pipefail
CLUSTER=$1 SERVICE=$2 IMAGE=$3 HEALTH_URL=$4

current_td() {
  aws ecs describe-services --cluster "$CLUSTER" --services "$SERVICE" \
    --query 'services[0].taskDefinition' --output text
}

# 1. Remember the known good version
PREV=$(current_td)

# 2. Copy it, changing only the image
aws ecs describe-task-definition --task-definition "$PREV" --query taskDefinition |
  jq --arg img "$IMAGE" '.containerDefinitions[0].image = $img
    | del(.taskDefinitionArn, .revision, .status, .requiresAttributes,
          .compatibilities, .registeredAt, .registeredBy)' > td.json
NEW=$(aws ecs register-task-definition --cli-input-json file://td.json \
  --query taskDefinition.taskDefinitionArn --output text)

rollback() {
  echo "Release failed. Rolling back to $PREV"
  aws ecs update-service --cluster "$CLUSTER" --service "$SERVICE" \
    --task-definition "$PREV" > /dev/null
  aws ecs wait services-stable --cluster "$CLUSTER" --services "$SERVICE"
  exit 1
}

# 3. Release
aws ecs update-service --cluster "$CLUSTER" --service "$SERVICE" \
  --task-definition "$NEW" > /dev/null || rollback

# 4. Verify: stable, really on the new version, and healthy
aws ecs wait services-stable --cluster "$CLUSTER" --services "$SERVICE" || rollback
[ "$(current_td)" = "$NEW" ] || rollback
curl -fsS --max-time 5 --retry 5 --retry-delay 10 --retry-all-errors "$HEALTH_URL" || rollback

echo "Release OK: $IMAGE"
