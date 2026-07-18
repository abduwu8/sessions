#!/usr/bin/env bash
#
# Node-RED Docker setup + API test helper.
# For standalone use WITHOUT Node-RED, use create-session.sh instead.
#
# Requires: docker, curl
# Optional: jq (pretty-prints JSON responses)
#
# Usage:
#   export GITHUB_TOKEN="your_token_here"
#   ./run.sh setup
#   ./run.sh test
#   ./run.sh test --quick
#   ./run.sh test --username alice --session-id demo1
#
# Env vars (all optional except GITHUB_TOKEN for setup):
#   GITHUB_TOKEN     GitHub PAT with repo push access (required for setup)
#   HOST_DOCS_PATH   Host folder mounted to /data/documents (default: ~/Documents)
#   CONTAINER_NAME   Docker container name (default: nodered-session-flow)
#   IMAGE_NAME       Docker image tag (default: nodered-custom:latest)
#   PORT             Host port for Node-RED (default: 1880)
#   NODERED_URL      API base URL for test (default: http://localhost:1880)

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONTAINER_NAME="${CONTAINER_NAME:-nodered-session-flow}"
IMAGE_NAME="${IMAGE_NAME:-nodered-custom:latest}"
HOST_DOCS_PATH="${HOST_DOCS_PATH:-$HOME/Documents}"
PORT="${PORT:-1880}"
NODERED_URL="${NODERED_URL:-http://localhost:${PORT}}"

require_token() {
  if [[ -z "${GITHUB_TOKEN:-}" ]]; then
    echo "Error: GITHUB_TOKEN is not set." >&2
    echo "" >&2
    echo "Export your GitHub personal access token first:" >&2
    echo "  export GITHUB_TOKEN=\"ghp_xxxxxxxx\"" >&2
    echo "" >&2
    echo "The token needs repo write access to push session branches." >&2
    exit 1
  fi
}

require_docker() {
  if ! command -v docker >/dev/null 2>&1; then
    echo "Error: docker is not installed or not in PATH." >&2
    exit 1
  fi
}

require_curl() {
  if ! command -v curl >/dev/null 2>&1; then
    echo "Error: curl is not installed or not in PATH." >&2
    exit 1
  fi
}

print_json() {
  if command -v jq >/dev/null 2>&1; then
    jq .
  else
    cat
  fi
}

cmd_setup() {
  require_token
  require_docker

  mkdir -p "$HOST_DOCS_PATH"

  cat > "$SCRIPT_DIR/Dockerfile.nodered-custom" <<'EOF'
FROM nodered/node-red:latest

USER root
RUN apk add --no-cache git zip unzip
USER node-red
EOF

  echo "Building Docker image: $IMAGE_NAME"
  docker build -t "$IMAGE_NAME" -f "$SCRIPT_DIR/Dockerfile.nodered-custom" "$SCRIPT_DIR"

  if docker ps -a --format '{{.Names}}' | grep -qx "$CONTAINER_NAME"; then
    echo "Removing existing container: $CONTAINER_NAME"
    docker rm -f "$CONTAINER_NAME" >/dev/null
  fi

  echo "Starting container: $CONTAINER_NAME"
  docker run -d \
    --name "$CONTAINER_NAME" \
    -p "${PORT}:1880" \
    -e "GITHUB_TOKEN=${GITHUB_TOKEN}" \
    -v "${HOST_DOCS_PATH}:/data/documents" \
    -v "node_red_data:/data" \
    "$IMAGE_NAME" >/dev/null

  echo ""
  echo "Node-RED is starting."
  echo "  UI:        ${NODERED_URL}"
  echo "  Container: $CONTAINER_NAME"
  echo "  Docs path: $HOST_DOCS_PATH"
  echo ""
  echo "Next steps:"
  echo "  1. Open ${NODERED_URL}"
  echo "  2. Menu -> Import -> select flows-fixed.json from this repo"
  echo "  3. Click Deploy"
  echo "  4. Run: ./run.sh test --quick"
}

cmd_test() {
  require_curl

  local mode="post"
  local username="testuser"
  local session_id=""

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --quick|-q)
        mode="get"
        shift
        ;;
      --username|-u)
        username="${2:?missing value for $1}"
        shift 2
        ;;
      --session-id|-s)
        session_id="${2:?missing value for $1}"
        shift 2
        ;;
      --url)
        NODERED_URL="${2:?missing value for $1}"
        shift 2
        ;;
      *)
        echo "Unknown test option: $1" >&2
        echo "Run: ./run.sh help" >&2
        exit 1
        ;;
    esac
  done

  if [[ "$mode" == "get" ]]; then
    local -a curl_args=(-sS -G "${NODERED_URL}/session/test" --data-urlencode "username=${username}")
    if [[ -n "$session_id" ]]; then
      curl_args+=(--data-urlencode "sessionId=${session_id}")
    fi
    echo "GET ${NODERED_URL}/session/test (username=${username}${session_id:+, sessionId=${session_id}})"
    curl "${curl_args[@]}" | print_json
    return
  fi

  if [[ -z "$session_id" ]]; then
    session_id="sess-$(date +%Y%m%d-%H%M%S)"
  fi

  local timestamp
  timestamp="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"

  local body
  body=$(cat <<EOF
{
  "username": "${username}",
  "sessionId": "${session_id}",
  "files": [
    {
      "path": "README.md",
      "content": "hello from run.sh at ${timestamp}"
    }
  ]
}
EOF
)

  echo "POST ${NODERED_URL}/session/create"
  echo "$body" | print_json
  echo ""

  curl -sS -X POST "${NODERED_URL}/session/create" \
    -H "Content-Type: application/json" \
    -d "$body" | print_json
}

cmd_status() {
  require_docker
  if docker ps --format '{{.Names}}' | grep -qx "$CONTAINER_NAME"; then
    echo "Container $CONTAINER_NAME is running."
    echo "  ${NODERED_URL}"
  else
    echo "Container $CONTAINER_NAME is not running."
    echo "Run: export GITHUB_TOKEN=... && ./run.sh setup"
    exit 1
  fi
}

cmd_help() {
  cat <<EOF
Node-RED Docker helper (optional — use create-session.sh for no Node-RED)

Standalone (no Node-RED, no Docker):
  export GITHUB_TOKEN="your_token_here"
  ./create-session.sh --quick
  ./create-session.sh --username abdul

Node-RED Docker setup:
  export GITHUB_TOKEN="your_token_here"
  ./run.sh setup

Test session creation:
  ./run.sh test --quick
  ./run.sh test
  ./run.sh test --username alice --session-id demo1

Other:
  ./run.sh status
  ./run.sh help

Environment variables:
  GITHUB_TOKEN      Required for setup
  HOST_DOCS_PATH    Default: ~/Documents
  PORT              Default: 1880
  NODERED_URL       Default: http://localhost:\$PORT
  CONTAINER_NAME    Default: nodered-session-flow
  IMAGE_NAME        Default: nodered-custom:latest
EOF
}

main() {
  local cmd="${1:-help}"
  shift || true

  case "$cmd" in
    setup)
      cmd_setup "$@"
      ;;
    test)
      cmd_test "$@"
      ;;
    status)
      cmd_status "$@"
      ;;
    help|-h|--help)
      cmd_help
      ;;
    *)
      echo "Unknown command: $cmd" >&2
      echo "Run: ./run.sh help" >&2
      exit 1
      ;;
  esac
}

main "$@"
