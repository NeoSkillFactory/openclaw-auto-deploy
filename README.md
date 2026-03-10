# openclaw-auto-deploy

![Audit](https://img.shields.io/badge/audit%3A%20PASS-brightgreen) ![License](https://img.shields.io/badge/license-MIT-blue) ![OpenClaw](https://img.shields.io/badge/OpenClaw-skill-orange)

> A skill that automatically deploys OpenClaw to a user's server with one-click setup, handling dependencies, configuration, and security settings to eliminate th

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

## Installation

### OpenClaw (recommended)

Copy the skill into your OpenClaw skills directory:

```bash
git clone https://github.com/NeoSkillFactory/openclaw-auto-deploy.git
cp -r openclaw-auto-deploy ~/.openclaw/skills/openclaw-auto-deploy
```

### Standalone

```bash
git clone https://github.com/NeoSkillFactory/openclaw-auto-deploy.git
cd openclaw-auto-deploy
npm install
```

## License

MIT © NeoSkillFactory
