---
name: openclaw-auto-deploy
description: "Deploys OpenClaw to remote servers via SSH with automated dependency installation, security configuration, and rollback support. Use when: deploy OpenClaw to server, install OpenClaw automatically, set up OpenClaw on VPS, auto-deploy OpenClaw remotely."
version: 1.0.0
metadata: {"openclaw": {"emoji": "🚀", "requires": {"bins": ["bash", "ssh", "jq", "curl"]}}}
---

# openclaw-auto-deploy

Deploys OpenClaw to remote or local servers with a single command. Handles system validation, dependency installation (Node.js, Git, etc.), security profile configuration, systemd service setup, and provides rollback on failure.

## Usage

```bash
# Validate a remote server before deployment
./scripts/validate.sh --host 192.168.1.100 --user deploy

# Deploy with production security profile
./scripts/deploy.sh --host 192.168.1.100 --user deploy --profile production

# Apply security configuration separately
./scripts/configure.sh --host 192.168.1.100 --user deploy --profile staging

# Rollback a failed deployment
./scripts/rollback.sh --host 192.168.1.100 --user deploy --timestamp 1709942400

# Local deployment for development
./scripts/deploy.sh --local --profile development
```

## When to use / when NOT to use

| Use when | Do NOT use when |
|----------|-----------------|
| Deploying OpenClaw to a fresh server | Managing an already-running OpenClaw instance |
| Setting up OpenClaw on a VPS or cloud VM | Building a CI/CD pipeline for OpenClaw |
| Configuring security profiles for environments | Setting up multi-server load-balanced clusters |
| Rolling back a failed deployment | Managing application-level OpenClaw plugins |
| Validating server readiness before deploy | Deploying non-OpenClaw applications |

## Key files

| File | Purpose |
|------|---------|
| scripts/deploy.sh | Main deployment script with SSH and dependency handling |
| scripts/validate.sh | System requirements validation before deployment |
| scripts/configure.sh | Security and environment configuration setup |
| scripts/rollback.sh | Rollback functionality for failed deployments |
| assets/security-profiles.json | Security templates for dev/staging/production |
| assets/config-template.yaml | Default OpenClaw configuration template |

## Security profiles

Three built-in profiles control TLS, authentication, rate limiting, and firewall rules:

- **development** -- TLS off, no auth, debug logging, high rate limits
- **staging** -- TLS on, auth required, info logging, moderate rate limits
- **production** -- TLS on, strict auth, warn logging, conservative rate limits, firewall enabled

## Edge cases and limitations

- Requires SSH key-based or password authentication with sudo privileges on the target server
- Only supports Linux distributions: Ubuntu, Debian, CentOS, RHEL, Fedora, Amazon Linux
- Node.js is installed via NodeSource if not already present; existing installations are preserved
- Rollback depends on backup files in `/tmp/openclaw-backup-*` which may be cleared on reboot
- Port 3000 (API) and 8080 (WebSocket) must be available on the target server
- Internet access is required on the target to clone the OpenClaw repository
