# Session Workspace Automation

Automates capture, packaging, and publication of session workspaces to Git. Each session is written to disk, archived as a zip file, and pushed to an isolated branch in a remote repository.

The project supports two execution paths:

1. **Standalone scripts** (recommended) — run locally with a single command; no Node-RED or Docker required.
2. **Node-RED flow** (optional) — HTTP API backed by a visual flow running in Docker.

## Features

- End-to-end pipeline: write files, zip, unzip, clone repo, commit, and push
- Configurable Git remote (GitHub, GitLab, Bitbucket)
- Universal commit message and Git author via environment variables
- Cross-platform scripts for Bash and PowerShell
- Optional Node-RED HTTP API with quick-test endpoint
- Token-based authentication; secrets kept in local `.env` (never committed)

## Architecture

```
Session input
    -> write files to local directory
    -> create zip archive
    -> unzip to work directory
    -> git clone target repo
    -> checkout branch session/{user}/{sessionId}
    -> copy files, commit, push
```

Branch naming convention: `session/{username}/{sessionId}`

## Requirements

### Standalone scripts

| Tool | Purpose |
|------|---------|
| Git | Clone, commit, push |
| Bash or PowerShell | Run scripts |
| zip / unzip | Bash path only (PowerShell uses built-in archive commands) |

### Node-RED path (optional)

| Tool | Purpose |
|------|---------|
| Docker | Run Node-RED container |
| Node-RED | Import and deploy `flows-fixed.json` |

## Quick Start

### 1. Clone and configure

```bash
git clone <repository-url>
cd noderedtest
cp .env.example .env
```

Edit `.env` and set at minimum:

```env
GITHUB_TOKEN=your_personal_access_token
GIT_REPO_URL=https://github.com/your-org/your-repo.git
```

Create the target repository on your Git host before running (an empty repo is fine). The token must have permission to push branches.

### 2. Run (standalone)

**PowerShell (Windows):**

```powershell
.\create-session.ps1
```

**Bash (macOS / Linux / Git Bash):**

```bash
./create-session.sh
```

On success you will see the branch name, local file paths, and a `PUSH_OK` confirmation.

## Configuration

All settings are read from `.env` in the project root.

| Variable | Required | Description |
|----------|----------|-------------|
| `GITHUB_TOKEN` | Yes | Personal access token with repo write access |
| `GIT_REPO_URL` | No | Target repository HTTPS URL |
| `SESSION_USERNAME` | No | Session owner name (default: `testuser`) |
| `COMMIT_MESSAGE` | No | Commit message used on every push |
| `GIT_AUTHOR_NAME` | No | Git commit author name |
| `GIT_AUTHOR_EMAIL` | No | Git commit author email |
| `SESSION_BASE_DIR` | No | Where session files and zips are stored |

### Commit message placeholders

Optional placeholders in `COMMIT_MESSAGE`:

| Placeholder | Replaced with |
|-------------|---------------|
| `{username}` | Session username |
| `{sessionId}` | Session ID |
| `{branch}` | Git branch name |
| `{date}` | UTC date (YYYY-MM-DD) |

Example:

```env
COMMIT_MESSAGE=chore(session): sync workspace snapshot for {username}/{sessionId}
```

For a fixed professional message on every run:

```env
COMMIT_MESSAGE=chore: sync session workspace snapshot
```

## Node-RED Setup (Optional)

Start the container:

```powershell
.\setup-nodered.ps1
```

Then:

1. Open `http://localhost:1880`
2. Import `flows-fixed.json`
3. Click **Deploy**

### API endpoints

**Create session (POST):**

```
POST http://localhost:1880/session/create
Content-Type: application/json

{
  "username": "alice",
  "sessionId": "demo1",
  "files": [
    { "path": "README.md", "content": "hello" }
  ]
}
```

Only `username` is required. `sessionId` and `files` are optional and receive sensible defaults.

**Quick test (GET):**

```
GET http://localhost:1880/session/test?username=alice
```

Example payloads are in `test-payload.json` and `test-payload-minimal.json`.

## Project Structure

```
.
├── create-session.sh       # Standalone session script (Bash)
├── create-session.ps1      # Standalone session script (PowerShell)
├── .env.example            # Configuration template
├── flows-fixed.json        # Node-RED flow definition
├── setup-nodered.ps1       # Docker setup for Node-RED path
├── Dockerfile.nodered-custom
├── test-payload.json       # Example API payload (full)
├── test-payload-minimal.json
├── run.sh                  # Node-RED Docker helper (Bash)
└── test-session.ps1        # Node-RED API test helper (PowerShell)
```

## Security

- Never commit `.env` or tokens to version control
- Copy `.env.example` to `.env` locally and keep `.env` private
- Use a token scoped only to the repositories you need
- Rotate tokens if they are ever exposed

## Supported Git Hosts

| Host | HTTPS URL example |
|------|-------------------|
| GitHub | `https://github.com/org/repo.git` |
| GitLab | `https://gitlab.com/group/repo.git` |
| Bitbucket | `https://bitbucket.org/workspace/repo.git` |

Authentication is handled automatically based on the repository URL.

## License

This project is provided as-is for demonstration and internal workflow automation.
