#!/usr/bin/env bash
#
# One command — creates a session end to end (no Node-RED, no Docker):
#   write files -> zip -> unzip -> git push
#
# First time:
#   1. cp .env.example .env
#   2. Put your GITHUB_TOKEN in .env
#   3. ./create-session.sh
#
# Every time after that:
#   ./create-session.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# --- load config from .env next to this script ---
if [[ -f "$SCRIPT_DIR/.env" ]]; then
  set -a
  # shellcheck disable=SC1091
  source "$SCRIPT_DIR/.env"
  set +a
fi

GIT_REPO_URL="${GIT_REPO_URL:-https://github.com/your-org/your-repo.git}"
SESSION_BASE_DIR="${SESSION_BASE_DIR:-$HOME/Documents/nodered-sessions}"
SESSION_WORK_DIR="${SESSION_WORK_DIR:-${TMPDIR:-/tmp}/nodered-sessions-work}"
USERNAME="${SESSION_USERNAME:-${USERNAME:-testuser}}"
GIT_TOKEN="${GITHUB_TOKEN:-${GIT_TOKEN:-}}"
COMMIT_MESSAGE="${COMMIT_MESSAGE:-chore: sync session workspace snapshot}"
GIT_AUTHOR_NAME="${GIT_AUTHOR_NAME:-Session Automation}"
GIT_AUTHOR_EMAIL="${GIT_AUTHOR_EMAIL:-automation@local}"

die() {
  echo ""
  echo "FAILED: $1" >&2
  exit 1
}

need() {
  command -v "$1" >/dev/null 2>&1 || die "$1 is not installed"
}

sanitize() {
  printf '%s' "$1" | tr -c 'a-zA-Z0-9_-' '_'
}

auth_repo_url() {
  case "$GIT_REPO_URL" in
    https://github.com/*)
      echo "https://x-access-token:${GIT_TOKEN}@github.com/${GIT_REPO_URL#https://github.com/}"
      ;;
    https://gitlab.com/*)
      echo "https://oauth2:${GIT_TOKEN}@gitlab.com/${GIT_REPO_URL#https://gitlab.com/}"
      ;;
    https://bitbucket.org/*)
      echo "https://x-token-auth:${GIT_TOKEN}@bitbucket.org/${GIT_REPO_URL#https://bitbucket.org/}"
      ;;
    *)
      echo "https://x-access-token:${GIT_TOKEN}@${GIT_REPO_URL#https://}"
      ;;
  esac
}

setup_token() {
  if [[ -n "$GIT_TOKEN" ]]; then
    return
  fi

  if [[ ! -f "$SCRIPT_DIR/.env" ]] && [[ -f "$SCRIPT_DIR/.env.example" ]]; then
    cp "$SCRIPT_DIR/.env.example" "$SCRIPT_DIR/.env"
    echo "Created .env from .env.example"
    echo "Edit .env, add your GITHUB_TOKEN, then run this script again."
    exit 1
  fi

  if [[ -t 0 ]]; then
    read -rsp "GITHUB_TOKEN: " GIT_TOKEN
    echo ""
    [[ -n "$GIT_TOKEN" ]] || die "token is required"
    return
  fi

  die "GITHUB_TOKEN not set. Copy .env.example to .env and add your token."
}

expand_commit_message() {
  local msg="$1"
  local user="$2"
  local session="$3"
  local branch_name="$4"
  local date_utc
  date_utc="$(date -u +"%Y-%m-%d")"
  msg="${msg//\{username\}/$user}"
  msg="${msg//\{sessionId\}/$session}"
  msg="${msg//\{branch\}/$branch_name}"
  msg="${msg//\{date\}/$date_utc}"
  printf '%s' "$msg"
}

main() {
  need git
  need zip
  need unzip
  setup_token

  local session_id="sess-$(date +%Y%m%d-%H%M%S)"
  local safe_user safe_session branch session_dir zip_path unzip_dir work_user_dir
  local repo_url src repo git_out commit_msg

  safe_user="$(sanitize "$USERNAME")"
  safe_session="$(sanitize "$session_id")"
  branch="session/${safe_user}/${safe_session}"
  session_dir="${SESSION_BASE_DIR}/${safe_user}/${safe_session}"
  zip_path="${SESSION_BASE_DIR}/${safe_user}/${safe_session}.zip"
  unzip_dir="${SESSION_WORK_DIR}/${safe_user}/${safe_session}"
  work_user_dir="${SESSION_BASE_DIR}/${safe_user}"

  echo "==> Session create"
  echo "    user:    ${safe_user}"
  echo "    session: ${safe_session}"
  echo "    branch:  ${branch}"
  echo "    repo:    ${GIT_REPO_URL}"
  echo "    commit:  $(expand_commit_message "$COMMIT_MESSAGE" "$safe_user" "$safe_session" "$branch")"
  echo ""

  echo "[1/4] Writing files..."
  mkdir -p "${session_dir}/src"
  cat > "${session_dir}/README.md" <<EOF
# Session ${safe_session}

User: ${safe_user}
Created: $(date -u +"%Y-%m-%dT%H:%M:%SZ")
EOF
  cat > "${session_dir}/src/index.js" <<EOF
console.log("session ${safe_session} by ${safe_user}");
EOF

  echo "[2/4] Zipping..."
  mkdir -p "$work_user_dir"
  (
    cd "$work_user_dir"
    rm -f "$zip_path"
    zip -r "$zip_path" "$safe_session" >/dev/null
  )

  echo "[3/4] Unzipping to work dir..."
  rm -rf "$unzip_dir"
  mkdir -p "$unzip_dir"
  unzip -o "$zip_path" -d "$unzip_dir" >/dev/null

  echo "[4/4] Git push..."
  repo_url="$(auth_repo_url)"
  src="${unzip_dir}/${safe_session}"
  repo="${unzip_dir}/repo"

  export GIT_TERMINAL_PROMPT=0
  rm -rf "$repo"
  git clone --depth 1 "$repo_url" "$repo"
  cd "$repo"
  git checkout -B "$branch"

  if [[ -d "$src" ]]; then
    cp -a "$src/." .
  else
    cp -a "${unzip_dir}/." .
  fi

  git add .
  if git diff --cached --quiet; then
    echo "No changes to commit"
  else
    commit_msg="$(expand_commit_message "$COMMIT_MESSAGE" "$safe_user" "$safe_session" "$branch")"
    git -c user.name="$GIT_AUTHOR_NAME" -c user.email="$GIT_AUTHOR_EMAIL" \
      commit -m "$commit_msg"
  fi

  git push -u origin "$branch"
  git_out="PUSH_OK branch=${branch}"

  echo ""
  echo "DONE"
  echo "  branch:     ${branch}"
  echo "  files:      ${session_dir}"
  echo "  zip:        ${zip_path}"
  echo "  git remote: ${GIT_REPO_URL}"
  echo ""
  echo "${git_out}"
}

main "$@"
