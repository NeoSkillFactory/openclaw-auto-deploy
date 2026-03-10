#!/usr/bin/env bash
set -euo pipefail

# rollback.sh - Rollback a failed OpenClaw deployment
# Usage: ./rollback.sh --host <server-ip> --user <ssh-user> --timestamp <deployment-timestamp>
#        ./rollback.sh --local --timestamp <deployment-timestamp>

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

HOST=""
USER=""
LOCAL_MODE=false
TIMESTAMP=""
INSTALL_DIR="/opt/openclaw"

usage() {
    echo "Usage: $0 [--host <server-ip> --user <ssh-user>] [--local] --timestamp <deployment-timestamp>"
    echo ""
    echo "Options:"
    echo "  --host       Target server IP or hostname"
    echo "  --user       SSH username for remote connection"
    echo "  --local      Rollback on the local system"
    echo "  --timestamp  Deployment timestamp to rollback (from deployment log)"
    echo "  --dir        Installation directory (default: /opt/openclaw)"
    echo "  --help       Show this help message"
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
            --timestamp) TIMESTAMP="$2"; shift 2 ;;
            --dir) INSTALL_DIR="$2"; shift 2 ;;
            --help) usage ;;
            *) log_err "Unknown option: $1"; usage ;;
        esac
    done

    if [[ -z "$TIMESTAMP" ]]; then
        log_err "--timestamp is required"
        usage
    fi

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

stop_service() {
    log_info "Stopping OpenClaw service..."
    if run_cmd "systemctl is-active openclaw" >/dev/null 2>&1; then
        run_cmd_sudo "systemctl stop openclaw"
        log_ok "Service stopped"
    else
        log_info "Service not running"
    fi
}

find_backup() {
    local backup_dir="/tmp/openclaw-backup-${TIMESTAMP}"
    log_info "Looking for backup at: $backup_dir"

    if run_cmd "test -d $backup_dir" 2>/dev/null; then
        log_ok "Backup found at $backup_dir"
        echo "$backup_dir"
        return 0
    else
        log_err "No backup found for timestamp $TIMESTAMP"
        log_info "Available backups:"
        run_cmd "ls -d /tmp/openclaw-backup-* 2>/dev/null || echo '  (none found)'"
        return 1
    fi
}

restore_backup() {
    local backup_dir="$1"

    log_info "Removing current installation at $INSTALL_DIR..."
    run_cmd_sudo "rm -rf ${INSTALL_DIR}"

    log_info "Restoring from backup..."
    local backup_content="${backup_dir}/$(basename "$INSTALL_DIR")"
    if run_cmd "test -d $backup_content" 2>/dev/null; then
        run_cmd_sudo "cp -r $backup_content $INSTALL_DIR"
    else
        run_cmd_sudo "cp -r $backup_dir $INSTALL_DIR"
    fi

    run_cmd_sudo "chown -R openclaw:openclaw $INSTALL_DIR 2>/dev/null || true"
    log_ok "Backup restored to $INSTALL_DIR"
}

clean_deployment() {
    log_info "Cleaning up failed deployment artifacts..."

    run_cmd "rm -f /tmp/openclaw-config.yaml 2>/dev/null || true"
    run_cmd "rm -f /tmp/openclaw-deploy-${TIMESTAMP}.log 2>/dev/null || true"

    log_ok "Deployment artifacts cleaned"
}

restart_service() {
    log_info "Attempting to restart OpenClaw service..."
    if run_cmd "test -f /etc/systemd/system/openclaw.service" 2>/dev/null; then
        run_cmd_sudo "systemctl start openclaw"
        if run_cmd "systemctl is-active openclaw" >/dev/null 2>&1; then
            log_ok "Service restarted successfully"
        else
            log_err "Service failed to start after rollback"
            return 1
        fi
    else
        log_info "No systemd service found, skipping restart"
    fi
}

main() {
    parse_args "$@"

    echo "========================================="
    echo " OpenClaw Deployment Rollback"
    echo "========================================="
    echo " Timestamp: $TIMESTAMP"
    echo " Target:    $(if [[ "$LOCAL_MODE" == true ]]; then echo "local"; else echo "${USER}@${HOST}"; fi)"
    echo "========================================="

    stop_service

    local backup_dir
    backup_dir=$(find_backup) || {
        log_err "Cannot rollback without a valid backup"
        exit 1
    }

    restore_backup "$backup_dir"
    clean_deployment
    restart_service || true

    echo ""
    echo "========================================="
    log_ok "Rollback completed successfully!"
    echo " Restored from: /tmp/openclaw-backup-${TIMESTAMP}"
    echo " Install dir:   $INSTALL_DIR"
    echo "========================================="
    exit 0
}

main "$@"
