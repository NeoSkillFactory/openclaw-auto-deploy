#!/usr/bin/env bash
set -euo pipefail

# validate.sh - Validates system requirements before OpenClaw deployment
# Usage: ./validate.sh --host <server-ip> --user <ssh-user>
#        ./validate.sh --local  (validate local system)

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ASSETS_DIR="$(cd "$SCRIPT_DIR/../assets" && pwd)"

HOST=""
USER=""
LOCAL_MODE=false
MIN_DISK_MB=500
MIN_RAM_MB=512

usage() {
    echo "Usage: $0 [--host <server-ip> --user <ssh-user>] [--local]"
    echo ""
    echo "Options:"
    echo "  --host    Target server IP or hostname"
    echo "  --user    SSH username for remote connection"
    echo "  --local   Validate the local system instead of a remote server"
    echo "  --help    Show this help message"
    exit 1
}

log_info() { echo "[INFO] $*"; }
log_ok() { echo "[OK]   $*"; }
log_err() { echo "[ERR]  $*" >&2; }

parse_args() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --host) HOST="$2"; shift 2 ;;
            --user) USER="$2"; shift 2 ;;
            --local) LOCAL_MODE=true; shift ;;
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
}

run_cmd() {
    if [[ "$LOCAL_MODE" == true ]]; then
        eval "$1"
    else
        ssh -o ConnectTimeout=10 -o StrictHostKeyChecking=accept-new "${USER}@${HOST}" "$1"
    fi
}

check_os() {
    log_info "Checking operating system..."
    local os_info
    os_info=$(run_cmd "cat /etc/os-release 2>/dev/null || echo 'unknown'")

    if echo "$os_info" | grep -qi "ubuntu\|debian\|centos\|rhel\|fedora\|amazon"; then
        local pretty_name
        pretty_name=$(echo "$os_info" | grep "PRETTY_NAME" | cut -d'"' -f2)
        log_ok "Supported OS detected: ${pretty_name:-Linux}"
        return 0
    else
        log_err "Unsupported or unrecognized operating system"
        return 1
    fi
}

check_disk_space() {
    log_info "Checking available disk space (minimum ${MIN_DISK_MB}MB)..."
    local available_kb
    available_kb=$(run_cmd "df / --output=avail | tail -1 | tr -d ' '")
    local available_mb=$((available_kb / 1024))

    if [[ "$available_mb" -ge "$MIN_DISK_MB" ]]; then
        log_ok "Disk space: ${available_mb}MB available"
        return 0
    else
        log_err "Insufficient disk space: ${available_mb}MB available, ${MIN_DISK_MB}MB required"
        return 1
    fi
}

check_memory() {
    log_info "Checking available memory (minimum ${MIN_RAM_MB}MB)..."
    local total_kb
    total_kb=$(run_cmd "grep MemTotal /proc/meminfo | awk '{print \$2}'")
    local total_mb=$((total_kb / 1024))

    if [[ "$total_mb" -ge "$MIN_RAM_MB" ]]; then
        log_ok "Memory: ${total_mb}MB total"
        return 0
    else
        log_err "Insufficient memory: ${total_mb}MB available, ${MIN_RAM_MB}MB required"
        return 1
    fi
}

check_connectivity() {
    if [[ "$LOCAL_MODE" == true ]]; then
        log_info "Checking internet connectivity..."
        if ping -c 1 -W 5 8.8.8.8 >/dev/null 2>&1 || curl -s --connect-timeout 5 https://github.com >/dev/null 2>&1; then
            log_ok "Internet connectivity available"
            return 0
        else
            log_err "No internet connectivity detected"
            return 1
        fi
    else
        log_info "Checking SSH connectivity to ${USER}@${HOST}..."
        if run_cmd "echo ok" >/dev/null 2>&1; then
            log_ok "SSH connection successful"
            return 0
        else
            log_err "Cannot connect to ${USER}@${HOST} via SSH"
            return 1
        fi
    fi
}

check_dependencies() {
    log_info "Checking for required tools..."
    local missing=()
    local tools=("bash" "curl" "tar")

    for tool in "${tools[@]}"; do
        if run_cmd "command -v $tool" >/dev/null 2>&1; then
            log_ok "Found: $tool"
        else
            missing+=("$tool")
            log_err "Missing: $tool"
        fi
    done

    if [[ ${#missing[@]} -gt 0 ]]; then
        log_err "Missing required tools: ${missing[*]}"
        return 1
    fi
    return 0
}

check_ports() {
    log_info "Checking if required ports are available..."
    local ports=(3000 8080)
    local blocked=()

    for port in "${ports[@]}"; do
        if run_cmd "ss -tlnp 2>/dev/null | grep -q ':${port} '" 2>/dev/null; then
            blocked+=("$port")
            log_err "Port $port is already in use"
        else
            log_ok "Port $port is available"
        fi
    done

    if [[ ${#blocked[@]} -gt 0 ]]; then
        log_err "Blocked ports: ${blocked[*]}. Stop services using these ports before deployment."
        return 1
    fi
    return 0
}

main() {
    parse_args "$@"

    echo "========================================="
    echo " OpenClaw Deployment Validation"
    echo "========================================="

    if [[ "$LOCAL_MODE" == true ]]; then
        log_info "Validating local system..."
    else
        log_info "Validating remote system: ${USER}@${HOST}"
    fi
    echo ""

    local errors=0

    check_os || ((errors++))
    check_disk_space || ((errors++))
    check_memory || ((errors++))
    check_dependencies || ((errors++))
    check_ports || ((errors++))

    echo ""
    echo "========================================="
    if [[ "$errors" -eq 0 ]]; then
        log_ok "All validation checks passed!"
        exit 0
    else
        log_err "$errors validation check(s) failed"
        exit 1
    fi
}

main "$@"
