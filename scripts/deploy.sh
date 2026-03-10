#!/usr/bin/env bash
set -euo pipefail

# deploy.sh - Main OpenClaw deployment script
# Usage: ./deploy.sh --host <server-ip> --user <ssh-user> [--profile <profile>]
#        ./deploy.sh --local [--profile <profile>]

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ASSETS_DIR="$(cd "$SCRIPT_DIR/../assets" && pwd)"

HOST=""
USER=""
PROFILE="production"
LOCAL_MODE=false
OPENCLAW_VERSION="latest"
INSTALL_DIR="/opt/openclaw"
BACKUP_DIR="/tmp/openclaw-backup-$(date +%s)"
DEPLOYMENT_TIMESTAMP="$(date +%s)"
DEPLOYMENT_LOG="/tmp/openclaw-deploy-${DEPLOYMENT_TIMESTAMP}.log"

usage() {
    echo "Usage: $0 [--host <server-ip> --user <ssh-user>] [--local] [--profile <profile>]"
    echo ""
    echo "Options:"
    echo "  --host      Target server IP or hostname"
    echo "  --user      SSH username for remote connection"
    echo "  --local     Deploy to the local system"
    echo "  --profile   Security profile: development, staging, production (default: production)"
    echo "  --version   OpenClaw version to install (default: latest)"
    echo "  --dir       Installation directory (default: /opt/openclaw)"
    echo "  --help      Show this help message"
    exit 1
}

log_info() { echo "[INFO]  $(date +%H:%M:%S) $*" | tee -a "$DEPLOYMENT_LOG"; }
log_ok() { echo "[OK]    $(date +%H:%M:%S) $*" | tee -a "$DEPLOYMENT_LOG"; }
log_err() { echo "[ERR]   $(date +%H:%M:%S) $*" | tee -a "$DEPLOYMENT_LOG" >&2; }
log_step() { echo "" | tee -a "$DEPLOYMENT_LOG"; echo ">>> $*" | tee -a "$DEPLOYMENT_LOG"; }

parse_args() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --host) HOST="$2"; shift 2 ;;
            --user) USER="$2"; shift 2 ;;
            --local) LOCAL_MODE=true; shift ;;
            --profile) PROFILE="$2"; shift 2 ;;
            --version) OPENCLAW_VERSION="$2"; shift 2 ;;
            --dir) INSTALL_DIR="$2"; shift 2 ;;
            --help) usage ;;
            *) log_err "Unknown option: $1"; usage ;;
        esac
    done

    if [[ "$LOCAL_MODE" == false ]]; then
        if [[ -z "$HOST" || -z "$USER" ]]; then
            log_err "Either --local or both --host and --user are required"
            usage
        fi
    fi

    if [[ "$PROFILE" != "development" && "$PROFILE" != "staging" && "$PROFILE" != "production" ]]; then
        log_err "Invalid profile: $PROFILE. Must be development, staging, or production."
        exit 1
    fi
}

run_cmd() {
    if [[ "$LOCAL_MODE" == true ]]; then
        eval "$1"
    else
        ssh -o ConnectTimeout=10 -o StrictHostKeyChecking=accept-new "${USER}@${HOST}" "$1"
    fi
}

run_cmd_sudo() {
    if [[ "$LOCAL_MODE" == true ]]; then
        if [[ "$(id -u)" -eq 0 ]]; then
            eval "$1"
        else
            sudo bash -c "$1"
        fi
    else
        ssh -o ConnectTimeout=10 -o StrictHostKeyChecking=accept-new "${USER}@${HOST}" "sudo bash -c '$1'"
    fi
}

validate_system() {
    log_step "Step 1: Validating system requirements"
    if ! bash "$SCRIPT_DIR/validate.sh" $(if [[ "$LOCAL_MODE" == true ]]; then echo "--local"; else echo "--host $HOST --user $USER"; fi); then
        log_err "System validation failed. Aborting deployment."
        exit 1
    fi
    log_ok "System validation passed"
}

backup_existing() {
    log_step "Step 2: Backing up existing installation"
    if run_cmd "test -d $INSTALL_DIR" 2>/dev/null; then
        log_info "Existing installation found at $INSTALL_DIR, creating backup..."
        run_cmd "mkdir -p $BACKUP_DIR"
        run_cmd "cp -r $INSTALL_DIR $BACKUP_DIR/"
        log_ok "Backup created at $BACKUP_DIR"
    else
        log_info "No existing installation found, skipping backup"
    fi
}

install_dependencies() {
    log_step "Step 3: Installing dependencies"

    log_info "Detecting package manager..."
    local pkg_manager=""
    if run_cmd "command -v apt-get" >/dev/null 2>&1; then
        pkg_manager="apt"
    elif run_cmd "command -v yum" >/dev/null 2>&1; then
        pkg_manager="yum"
    elif run_cmd "command -v dnf" >/dev/null 2>&1; then
        pkg_manager="dnf"
    else
        log_err "No supported package manager found (apt, yum, dnf)"
        exit 1
    fi
    log_ok "Package manager: $pkg_manager"

    log_info "Updating package lists..."
    case "$pkg_manager" in
        apt) run_cmd_sudo "apt-get update -qq" ;;
        yum) run_cmd_sudo "yum check-update" || true ;;
        dnf) run_cmd_sudo "dnf check-update" || true ;;
    esac

    log_info "Installing required packages..."
    local packages="git curl wget jq"
    case "$pkg_manager" in
        apt) run_cmd_sudo "DEBIAN_FRONTEND=noninteractive apt-get install -y -qq $packages" ;;
        yum) run_cmd_sudo "yum install -y -q $packages" ;;
        dnf) run_cmd_sudo "dnf install -y -q $packages" ;;
    esac
    log_ok "System packages installed"

    log_info "Checking for Node.js..."
    if ! run_cmd "command -v node" >/dev/null 2>&1; then
        log_info "Installing Node.js via NodeSource..."
        run_cmd_sudo "curl -fsSL https://deb.nodesource.com/setup_20.x | bash -"
        case "$pkg_manager" in
            apt) run_cmd_sudo "DEBIAN_FRONTEND=noninteractive apt-get install -y -qq nodejs" ;;
            yum) run_cmd_sudo "yum install -y -q nodejs" ;;
            dnf) run_cmd_sudo "dnf install -y -q nodejs" ;;
        esac
        log_ok "Node.js installed"
    else
        local node_version
        node_version=$(run_cmd "node --version")
        log_ok "Node.js already installed: $node_version"
    fi
}

deploy_openclaw() {
    log_step "Step 4: Deploying OpenClaw"

    log_info "Creating installation directory..."
    run_cmd_sudo "mkdir -p $INSTALL_DIR"
    run_cmd_sudo "chown \$(whoami):\$(whoami) $INSTALL_DIR || true"

    log_info "Downloading OpenClaw ${OPENCLAW_VERSION}..."
    run_cmd "cd $INSTALL_DIR && git clone --depth 1 https://github.com/openclaw/openclaw.git . 2>/dev/null || (cd $INSTALL_DIR && git pull origin main)"

    log_info "Installing Node.js dependencies..."
    run_cmd "cd $INSTALL_DIR && npm install --production 2>&1"

    log_ok "OpenClaw deployed to $INSTALL_DIR"
}

apply_configuration() {
    log_step "Step 5: Applying configuration"

    log_info "Applying security profile: $PROFILE"
    bash "$SCRIPT_DIR/configure.sh" \
        $(if [[ "$LOCAL_MODE" == true ]]; then echo "--local"; else echo "--host $HOST --user $USER"; fi) \
        --profile "$PROFILE" \
        --dir "$INSTALL_DIR"

    log_ok "Configuration applied"
}

create_systemd_service() {
    log_step "Step 6: Setting up systemd service"

    local service_content="[Unit]
Description=OpenClaw Agent Platform
After=network.target

[Service]
Type=simple
User=openclaw
WorkingDirectory=${INSTALL_DIR}
ExecStart=/usr/bin/node ${INSTALL_DIR}/index.js
Restart=on-failure
RestartSec=10
StandardOutput=journal
StandardError=journal
Environment=NODE_ENV=${PROFILE}

[Install]
WantedBy=multi-user.target"

    run_cmd "echo '$service_content' > /tmp/openclaw.service"
    run_cmd_sudo "mv /tmp/openclaw.service /etc/systemd/system/openclaw.service"
    run_cmd_sudo "systemctl daemon-reload"
    run_cmd_sudo "systemctl enable openclaw.service"

    log_ok "Systemd service created and enabled"
}

save_deployment_info() {
    log_step "Step 7: Saving deployment metadata"

    local deploy_info="{
  \"timestamp\": ${DEPLOYMENT_TIMESTAMP},
  \"version\": \"${OPENCLAW_VERSION}\",
  \"profile\": \"${PROFILE}\",
  \"install_dir\": \"${INSTALL_DIR}\",
  \"backup_dir\": \"${BACKUP_DIR}\",
  \"deployed_by\": \"$(whoami)\"
}"

    run_cmd "echo '${deploy_info}' > ${INSTALL_DIR}/.deployment-info.json"
    log_ok "Deployment metadata saved"
}

main() {
    parse_args "$@"

    echo "========================================="
    echo " OpenClaw Auto-Deploy"
    echo "========================================="
    echo " Profile:  $PROFILE"
    echo " Version:  $OPENCLAW_VERSION"
    echo " Target:   $(if [[ "$LOCAL_MODE" == true ]]; then echo "local"; else echo "${USER}@${HOST}"; fi)"
    echo " Log:      $DEPLOYMENT_LOG"
    echo "========================================="

    local start_time
    start_time=$(date +%s)

    validate_system
    backup_existing
    install_dependencies
    deploy_openclaw
    apply_configuration
    create_systemd_service
    save_deployment_info

    local end_time
    end_time=$(date +%s)
    local duration=$((end_time - start_time))

    echo ""
    echo "========================================="
    log_ok "OpenClaw deployment completed successfully!"
    echo " Duration:  ${duration}s"
    echo " Profile:   $PROFILE"
    echo " Location:  $INSTALL_DIR"
    echo " Service:   systemctl start openclaw"
    echo " Log:       $DEPLOYMENT_LOG"
    echo "========================================="
    exit 0
}

main "$@"
