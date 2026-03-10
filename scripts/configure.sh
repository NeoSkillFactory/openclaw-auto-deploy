#!/usr/bin/env bash
set -euo pipefail

# configure.sh - Apply OpenClaw security and environment configuration
# Usage: ./configure.sh --profile <profile> [--host <ip> --user <user>] [--local] [--dir <path>]

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ASSETS_DIR="$(cd "$SCRIPT_DIR/../assets" && pwd)"

HOST=""
USER=""
PROFILE="production"
LOCAL_MODE=false
INSTALL_DIR="/opt/openclaw"
CONFIG_OUTPUT="/tmp/openclaw-config.yaml"

usage() {
    echo "Usage: $0 --profile <profile> [--host <ip> --user <user>] [--local] [--dir <path>]"
    echo ""
    echo "Options:"
    echo "  --profile   Security profile: development, staging, production (default: production)"
    echo "  --host      Target server IP or hostname"
    echo "  --user      SSH username"
    echo "  --local     Configure the local system"
    echo "  --dir       OpenClaw installation directory (default: /opt/openclaw)"
    echo "  --help      Show this help message"
    exit 1
}

log_info() { echo "[INFO]  $*"; }
log_ok() { echo "[OK]    $*"; }
log_err() { echo "[ERR]  $*" >&2; }

parse_args() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --host) HOST="$2"; shift 2 ;;
            --user) USER="$2"; shift 2 ;;
            --local) LOCAL_MODE=true; shift ;;
            --profile) PROFILE="$2"; shift 2 ;;
            --dir) INSTALL_DIR="$2"; shift 2 ;;
            --help) usage ;;
            *) log_err "Unknown option: $1"; usage ;;
        esac
    done

    if [[ "$LOCAL_MODE" == false && (-z "$HOST" || -z "$USER") ]]; then
        log_err "Either --local or both --host and --user are required"
        usage
    fi
}

run_cmd() {
    if [[ "$LOCAL_MODE" == true ]]; then
        eval "$1"
    else
        ssh -o ConnectTimeout=10 -o StrictHostKeyChecking=accept-new "${USER}@${HOST}" "$1"
    fi
}

load_security_profile() {
    local profiles_file="$ASSETS_DIR/security-profiles.json"

    if [[ ! -f "$profiles_file" ]]; then
        log_err "Security profiles file not found: $profiles_file"
        exit 1
    fi

    if ! command -v jq >/dev/null 2>&1; then
        log_err "jq is required to parse security profiles"
        exit 1
    fi

    if ! jq -e ".${PROFILE}" "$profiles_file" >/dev/null 2>&1; then
        log_err "Profile '$PROFILE' not found in security-profiles.json"
        exit 1
    fi

    log_ok "Loaded security profile: $PROFILE"
}

generate_config() {
    log_info "Generating configuration from template..."

    local template_file="$ASSETS_DIR/config-template.yaml"
    local profiles_file="$ASSETS_DIR/security-profiles.json"

    if [[ ! -f "$template_file" ]]; then
        log_err "Config template not found: $template_file"
        exit 1
    fi

    local tls_enabled rate_limit_rpm session_timeout log_level cors_origins auth_required
    tls_enabled=$(jq -r ".${PROFILE}.tls_enabled" "$profiles_file")
    rate_limit_rpm=$(jq -r ".${PROFILE}.rate_limit_rpm" "$profiles_file")
    session_timeout=$(jq -r ".${PROFILE}.session_timeout_minutes" "$profiles_file")
    log_level=$(jq -r ".${PROFILE}.log_level" "$profiles_file")
    cors_origins=$(jq -r ".${PROFILE}.cors_origins" "$profiles_file")
    auth_required=$(jq -r ".${PROFILE}.auth_required" "$profiles_file")

    local api_key
    api_key=$(openssl rand -hex 32 2>/dev/null || head -c 64 /dev/urandom | od -An -tx1 | tr -d ' \n')

    sed \
        -e "s|{{ENVIRONMENT}}|${PROFILE}|g" \
        -e "s|{{INSTALL_DIR}}|${INSTALL_DIR}|g" \
        -e "s|{{TLS_ENABLED}}|${tls_enabled}|g" \
        -e "s|{{RATE_LIMIT_RPM}}|${rate_limit_rpm}|g" \
        -e "s|{{SESSION_TIMEOUT}}|${session_timeout}|g" \
        -e "s|{{LOG_LEVEL}}|${log_level}|g" \
        -e "s|{{CORS_ORIGINS}}|${cors_origins}|g" \
        -e "s|{{AUTH_REQUIRED}}|${auth_required}|g" \
        -e "s|{{API_KEY}}|${api_key}|g" \
        "$template_file" > "$CONFIG_OUTPUT"

    log_ok "Configuration generated: $CONFIG_OUTPUT"
}

apply_config() {
    log_info "Applying configuration to ${INSTALL_DIR}..."

    if [[ "$LOCAL_MODE" == true ]]; then
        mkdir -p "${INSTALL_DIR}" 2>/dev/null || true
        cp "$CONFIG_OUTPUT" "${INSTALL_DIR}/config.yaml"
        chmod 600 "${INSTALL_DIR}/config.yaml"
    else
        scp -o ConnectTimeout=10 "$CONFIG_OUTPUT" "${USER}@${HOST}:/tmp/openclaw-config.yaml"
        run_cmd "mkdir -p ${INSTALL_DIR} 2>/dev/null || true"
        run_cmd "cp /tmp/openclaw-config.yaml ${INSTALL_DIR}/config.yaml"
        run_cmd "chmod 600 ${INSTALL_DIR}/config.yaml"
    fi

    log_ok "Configuration applied to ${INSTALL_DIR}/config.yaml"
}

setup_firewall() {
    log_info "Configuring firewall rules for profile: $PROFILE..."

    local profiles_file="$ASSETS_DIR/security-profiles.json"
    local firewall_enabled
    firewall_enabled=$(jq -r ".${PROFILE}.firewall_enabled" "$profiles_file")

    if [[ "$firewall_enabled" != "true" ]]; then
        log_info "Firewall configuration skipped (disabled in profile)"
        return 0
    fi

    if run_cmd "command -v ufw" >/dev/null 2>&1; then
        log_info "Configuring UFW firewall..."
        run_cmd "sudo ufw allow 3000/tcp comment 'OpenClaw API' 2>/dev/null || true"
        run_cmd "sudo ufw allow 8080/tcp comment 'OpenClaw WebSocket' 2>/dev/null || true"
        log_ok "UFW rules applied"
    else
        log_info "UFW not available, skipping firewall configuration"
    fi
}

create_user() {
    log_info "Setting up openclaw system user..."

    if run_cmd "id openclaw" >/dev/null 2>&1; then
        log_info "User 'openclaw' already exists"
    else
        run_cmd "sudo useradd --system --home-dir ${INSTALL_DIR} --shell /usr/sbin/nologin openclaw 2>/dev/null || true"
        log_ok "System user 'openclaw' created"
    fi

    run_cmd "sudo chown -R openclaw:openclaw ${INSTALL_DIR} 2>/dev/null || true"
    log_ok "Ownership set for ${INSTALL_DIR}"
}

main() {
    parse_args "$@"

    echo "========================================="
    echo " OpenClaw Configuration"
    echo "========================================="
    echo " Profile:  $PROFILE"
    echo " Target:   $(if [[ "$LOCAL_MODE" == true ]]; then echo "local"; else echo "${USER}@${HOST}"; fi)"
    echo "========================================="

    load_security_profile
    generate_config
    apply_config
    setup_firewall
    create_user

    echo ""
    log_ok "Configuration complete!"
    echo " Config file: ${INSTALL_DIR}/config.yaml"
    echo " Profile:     $PROFILE"
}

main "$@"
