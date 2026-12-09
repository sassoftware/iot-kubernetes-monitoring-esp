#!/bin/bash

set -e -o pipefail

docker_command=(docker)
case "$#" in
  0) ;;
  1)
    if [ "$1" != "--sudo" ]; then
      echo "Usage: bash run_for_edge.sh [--sudo]" >&2
      exit 1
    fi
    docker_command=(sudo docker)
    ;;
  *)
    echo "Usage: bash run_for_edge.sh [--sudo]" >&2
    exit 1
    ;;
esac

# Set USER_DIR to the root folder
export USER_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MONITORING_DIR="${USER_DIR}/monitoring"
EDGE_DIR="${MONITORING_DIR}/edge"

# Load environment variables from monitoring/user.env
userEnv=$(grep -v '^[[:blank:]]*$' "$MONITORING_DIR/user.env" | grep -v '^#' | xargs)
export $userEnv

# Check required variables are set
for variable in EDGE_HOST_NAME EDGE_HOST_PORT SCRAPE_INTERVAL; do
  if [ -z "${!variable:-}" ]; then
    echo "Error: ${variable} must be set in monitoring/user.env or the environment." >&2
    exit 1
  fi
done

edge_target="${EDGE_HOST_NAME}:${EDGE_HOST_PORT}"

# Generate prometheus.yaml from template
sed \
  -e "s|TEMPLATE_SCRAPE_INTERVAL|$SCRAPE_INTERVAL|g" \
  -e "s|TEMPLATE_EDGE_TARGET|$edge_target|g" \
  "$EDGE_DIR/prometheus.yaml.template" > "$EDGE_DIR/prometheus.yaml"

# Process templates
bash "${PROCESS_TEMPLATES_SCRIPT}"

# Start Prometheus and Grafana containers
"${docker_command[@]}" run -d -p 9090:9090 \
  --mount "type=bind,source=$EDGE_DIR/prometheus.yaml,target=/etc/prometheus/prometheus.yml,readonly" \
  --mount "type=bind,source=$EDGE_DIR/memory_rules.yml,target=/etc/prometheus/memory_rules.yml,readonly" \
  -v prometheus-data:/prometheus \
  prom/prometheus

"${docker_command[@]}" run -d -p 3000:3000 \
  -e "GF_USERS_DEFAULT_THEME=light" \
  -v grafana-data:/var/lib/grafana \
  grafana/grafana