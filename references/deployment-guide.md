# Deployment Guide

## Quick Start

```bash
# 1. Validate the target system
./scripts/validate.sh --host 192.168.1.100 --user deploy

# 2. Deploy OpenClaw
./scripts/deploy.sh --host 192.168.1.100 --user deploy --profile production

# 3. Start the service
ssh deploy@192.168.1.100 "sudo systemctl start openclaw"
```

## Local Deployment

```bash
# Deploy locally (for development/testing)
./scripts/validate.sh --local
./scripts/deploy.sh --local --profile development
```

## Security Profiles

### Development
- TLS disabled, no authentication required
- High rate limits, debug logging enabled
- No firewall rules applied

### Staging
- TLS enabled, authentication required
- Moderate rate limits, info-level logging
- Firewall rules applied

### Production
- TLS enabled, strict authentication
- Conservative rate limits, warn-level logging
- Firewall rules applied, HSTS enabled

## Rollback

If deployment fails, rollback to the previous state:

```bash
# The deployment timestamp is shown in the deployment output
./scripts/rollback.sh --host 192.168.1.100 --user deploy --timestamp 1709942400
```

## Troubleshooting

### Connection refused
- Verify SSH access: `ssh user@host "echo ok"`
- Check if port 22 is open on the target

### Insufficient permissions
- Ensure the SSH user has sudo access
- Try: `ssh user@host "sudo whoami"` — should return `root`

### Port already in use
- Check what's using the port: `ss -tlnp | grep :3000`
- Stop the conflicting service or change the OpenClaw port in config

### Service won't start after deployment
- Check logs: `journalctl -u openclaw -n 50`
- Verify config: `cat /opt/openclaw/config.yaml`
- Check Node.js: `node --version`
