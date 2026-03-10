# System Requirements

## Supported Operating Systems

- Ubuntu 20.04 LTS, 22.04 LTS, 24.04 LTS
- Debian 11, 12
- CentOS 8, 9
- RHEL 8, 9
- Fedora 38+
- Amazon Linux 2, 2023

## Minimum Hardware

| Resource | Minimum | Recommended |
|----------|---------|-------------|
| CPU      | 1 core  | 2+ cores    |
| RAM      | 512 MB  | 2 GB        |
| Disk     | 500 MB  | 5 GB        |

## Required Software

| Package  | Minimum Version | Purpose                    |
|----------|-----------------|----------------------------|
| bash     | 4.0+            | Script execution           |
| curl     | 7.0+            | HTTP requests              |
| tar      | 1.0+            | Archive extraction         |
| git      | 2.0+            | Source code management     |
| Node.js  | 18.0+           | OpenClaw runtime           |
| npm      | 9.0+            | Package management         |
| jq       | 1.5+            | JSON processing            |

## Network Requirements

| Port | Protocol | Purpose            |
|------|----------|--------------------|
| 22   | TCP      | SSH access         |
| 3000 | TCP      | OpenClaw API       |
| 8080 | TCP      | WebSocket          |
| 443  | TCP      | HTTPS (production) |

## SSH Access

- Password or key-based authentication
- User must have sudo privileges for system package installation
- `StrictHostKeyChecking=accept-new` is used for first connections
