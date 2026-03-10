#!/usr/bin/env bash
set -euo pipefail

# test.sh - Tests for openclaw-auto-deploy scripts
# Runs validation checks without requiring a real server

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILL_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
PASS=0
FAIL=0

assert_eq() {
    local desc="$1" expected="$2" actual="$3"
    if [[ "$expected" == "$actual" ]]; then
        echo "[PASS] $desc"
        PASS=$((PASS + 1))
    else
        echo "[FAIL] $desc: expected '$expected', got '$actual'"
        FAIL=$((FAIL + 1))
    fi
}

assert_file_exists() {
    local desc="$1" path="$2"
    if [[ -f "$path" ]]; then
        echo "[PASS] $desc"
        PASS=$((PASS + 1))
    else
        echo "[FAIL] $desc: file not found: $path"
        FAIL=$((FAIL + 1))
    fi
}

assert_executable() {
    local desc="$1" path="$2"
    if [[ -x "$path" ]]; then
        echo "[PASS] $desc"
        PASS=$((PASS + 1))
    else
        echo "[FAIL] $desc: not executable: $path"
        FAIL=$((FAIL + 1))
    fi
}

assert_exit_code() {
    local desc="$1" expected="$2"
    shift 2
    local actual=0
    "$@" >/dev/null 2>&1 || actual=$?
    if [[ "$expected" == "$actual" ]]; then
        echo "[PASS] $desc"
        PASS=$((PASS + 1))
    else
        echo "[FAIL] $desc: expected exit $expected, got $actual"
        FAIL=$((FAIL + 1))
    fi
}

assert_contains() {
    local desc="$1" needle="$2" haystack="$3"
    if echo "$haystack" | grep -q "$needle"; then
        echo "[PASS] $desc"
        PASS=$((PASS + 1))
    else
        echo "[FAIL] $desc: '$needle' not found in output"
        FAIL=$((FAIL + 1))
    fi
}

echo "========================================="
echo " openclaw-auto-deploy Test Suite"
echo "========================================="
echo ""

# --- File structure tests ---
echo "--- File Structure Tests ---"

assert_file_exists "SKILL.md exists" "$SKILL_DIR/SKILL.md"
assert_file_exists "package.json exists" "$SKILL_DIR/package.json"
assert_file_exists "deploy.sh exists" "$SKILL_DIR/scripts/deploy.sh"
assert_file_exists "validate.sh exists" "$SKILL_DIR/scripts/validate.sh"
assert_file_exists "configure.sh exists" "$SKILL_DIR/scripts/configure.sh"
assert_file_exists "rollback.sh exists" "$SKILL_DIR/scripts/rollback.sh"
assert_file_exists "security-profiles.json exists" "$SKILL_DIR/assets/security-profiles.json"
assert_file_exists "config-template.yaml exists" "$SKILL_DIR/assets/config-template.yaml"
assert_file_exists "requirements.md exists" "$SKILL_DIR/references/requirements.md"
assert_file_exists "deployment-guide.md exists" "$SKILL_DIR/references/deployment-guide.md"

echo ""
echo "--- Executable Tests ---"

assert_executable "deploy.sh is executable" "$SKILL_DIR/scripts/deploy.sh"
assert_executable "validate.sh is executable" "$SKILL_DIR/scripts/validate.sh"
assert_executable "configure.sh is executable" "$SKILL_DIR/scripts/configure.sh"
assert_executable "rollback.sh is executable" "$SKILL_DIR/scripts/rollback.sh"

echo ""
echo "--- SKILL.md Frontmatter Tests ---"

skill_content=$(cat "$SKILL_DIR/SKILL.md")
assert_contains "SKILL.md has name field" "name:" "$skill_content"
assert_contains "SKILL.md has description field" "description:" "$skill_content"
assert_contains "SKILL.md has YAML frontmatter start" "^---" "$skill_content"

echo ""
echo "--- Security Profiles Tests ---"

profiles_file="$SKILL_DIR/assets/security-profiles.json"
if command -v jq >/dev/null 2>&1; then
    # Validate JSON syntax
    if jq empty "$profiles_file" 2>/dev/null; then
        echo "[PASS] security-profiles.json is valid JSON"
        PASS=$((PASS + 1))
    else
        echo "[FAIL] security-profiles.json is invalid JSON"
        FAIL=$((FAIL + 1))
    fi

    # Check all three profiles exist
    for profile in development staging production; do
        if jq -e ".$profile" "$profiles_file" >/dev/null 2>&1; then
            echo "[PASS] Profile '$profile' exists in security-profiles.json"
            PASS=$((PASS + 1))
        else
            echo "[FAIL] Profile '$profile' missing from security-profiles.json"
            FAIL=$((FAIL + 1))
        fi
    done

    # Check required fields in production profile
    for field in tls_enabled rate_limit_rpm session_timeout_minutes log_level cors_origins auth_required firewall_enabled; do
        if jq -e ".production.$field" "$profiles_file" >/dev/null 2>&1; then
            echo "[PASS] Production profile has field '$field'"
            PASS=$((PASS + 1))
        else
            echo "[FAIL] Production profile missing field '$field'"
            FAIL=$((FAIL + 1))
        fi
    done

    # Validate production security settings
    tls=$(jq -r '.production.tls_enabled' "$profiles_file")
    assert_eq "Production TLS is enabled" "true" "$tls"

    auth=$(jq -r '.production.auth_required' "$profiles_file")
    assert_eq "Production auth is required" "true" "$auth"

    firewall=$(jq -r '.production.firewall_enabled' "$profiles_file")
    assert_eq "Production firewall is enabled" "true" "$firewall"
else
    echo "[SKIP] jq not available, skipping JSON tests"
fi

echo ""
echo "--- Config Template Tests ---"

template_content=$(cat "$SKILL_DIR/assets/config-template.yaml")
for placeholder in "{{ENVIRONMENT}}" "{{INSTALL_DIR}}" "{{TLS_ENABLED}}" "{{RATE_LIMIT_RPM}}" "{{SESSION_TIMEOUT}}" "{{LOG_LEVEL}}" "{{API_KEY}}"; do
    assert_contains "Config template has placeholder $placeholder" "$placeholder" "$template_content"
done

echo ""
echo "--- Script Usage/Help Tests ---"

assert_exit_code "validate.sh --help exits 1" 1 bash "$SKILL_DIR/scripts/validate.sh" --help
assert_exit_code "deploy.sh --help exits 1" 1 bash "$SKILL_DIR/scripts/deploy.sh" --help
assert_exit_code "configure.sh --help exits 1" 1 bash "$SKILL_DIR/scripts/configure.sh" --help
assert_exit_code "rollback.sh --help exits 1" 1 bash "$SKILL_DIR/scripts/rollback.sh" --help

echo ""
echo "--- Argument Validation Tests ---"

assert_exit_code "deploy.sh fails without args" 1 bash "$SKILL_DIR/scripts/deploy.sh"
assert_exit_code "validate.sh fails without args" 1 bash "$SKILL_DIR/scripts/validate.sh"
assert_exit_code "configure.sh fails without args" 1 bash "$SKILL_DIR/scripts/configure.sh"
assert_exit_code "rollback.sh fails without timestamp" 1 bash "$SKILL_DIR/scripts/rollback.sh" --local
assert_exit_code "deploy.sh rejects invalid profile" 1 bash "$SKILL_DIR/scripts/deploy.sh" --local --profile invalid

echo ""
echo "--- Local Validation Test ---"

validate_output=$(bash "$SKILL_DIR/scripts/validate.sh" --local 2>&1 || true)
assert_contains "validate.sh outputs validation header" "OpenClaw Deployment Validation" "$validate_output"
assert_contains "validate.sh checks OS" "Checking operating system" "$validate_output"
assert_contains "validate.sh checks disk" "Checking available disk space" "$validate_output"
assert_contains "validate.sh checks memory" "Checking available memory" "$validate_output"

echo ""
echo "--- Configure Dry-Run Test ---"

# Test that configure.sh can generate a config from template
TEMP_DIR=$(mktemp -d)
configure_output=$(bash "$SKILL_DIR/scripts/configure.sh" --local --profile development --dir "$TEMP_DIR" 2>&1 || true)
assert_contains "configure.sh loads profile" "Loaded security profile" "$configure_output"
assert_contains "configure.sh generates config" "Configuration generated" "$configure_output"

if [[ -f "$TEMP_DIR/config.yaml" ]]; then
    echo "[PASS] config.yaml was generated"
    PASS=$((PASS + 1))

    config_content=$(cat "$TEMP_DIR/config.yaml")
    assert_contains "Generated config has environment" "development" "$config_content"
    assert_contains "Generated config has no raw placeholders" "" "$(echo "$config_content" | grep '{{' || echo '')"
else
    echo "[FAIL] config.yaml was not generated at $TEMP_DIR/config.yaml"
    FAIL=$((FAIL + 1))
fi
rm -rf "$TEMP_DIR"

echo ""
echo "--- package.json Tests ---"

pkg_content=$(cat "$SKILL_DIR/package.json")
if echo "$pkg_content" | jq empty 2>/dev/null; then
    echo "[PASS] package.json is valid JSON"
    PASS=$((PASS + 1))

    pkg_name=$(echo "$pkg_content" | jq -r '.name')
    assert_eq "package.json name is correct" "openclaw-auto-deploy" "$pkg_name"

    pkg_test=$(echo "$pkg_content" | jq -r '.scripts.test')
    assert_contains "package.json has test script" "test.sh" "$pkg_test"
else
    echo "[FAIL] package.json is invalid JSON"
    FAIL=$((FAIL + 1))
fi

echo ""
echo "--- LICENSE and _meta.json Tests ---"

assert_file_exists "LICENSE exists" "$SKILL_DIR/LICENSE"
if [[ -f "$SKILL_DIR/LICENSE" ]]; then
    license_content=$(cat "$SKILL_DIR/LICENSE")
    assert_contains "LICENSE is MIT" "MIT License" "$license_content"
    assert_contains "LICENSE has NeoSkillFactory" "NeoSkillFactory" "$license_content"
fi

assert_file_exists "_meta.json exists" "$SKILL_DIR/_meta.json"
if [[ -f "$SKILL_DIR/_meta.json" ]]; then
    if jq empty "$SKILL_DIR/_meta.json" 2>/dev/null; then
        echo "[PASS] _meta.json is valid JSON"
        PASS=$((PASS + 1))
        meta_name=$(jq -r '.name' "$SKILL_DIR/_meta.json")
        assert_eq "_meta.json name matches" "openclaw-auto-deploy" "$meta_name"
    else
        echo "[FAIL] _meta.json is invalid JSON"
        FAIL=$((FAIL + 1))
    fi
fi

assert_file_exists ".gitignore exists" "$SKILL_DIR/.gitignore"
if [[ -f "$SKILL_DIR/.gitignore" ]]; then
    gitignore_content=$(cat "$SKILL_DIR/.gitignore")
    assert_contains ".gitignore excludes .env files" ".env" "$gitignore_content"
fi

echo ""
echo "--- SKILL.md OpenClaw Format Tests ---"

assert_contains "SKILL.md has version field" "version:" "$skill_content"
assert_contains "SKILL.md has metadata field" "metadata:" "$skill_content"
assert_contains "SKILL.md description has Use when" "Use when:" "$skill_content"

echo ""
echo "--- Configure Profile Variation Tests ---"

# Test staging profile
TEMP_DIR2=$(mktemp -d)
staging_output=$(bash "$SKILL_DIR/scripts/configure.sh" --local --profile staging --dir "$TEMP_DIR2" 2>&1 || true)
if [[ -f "$TEMP_DIR2/config.yaml" ]]; then
    staging_config=$(cat "$TEMP_DIR2/config.yaml")
    assert_contains "Staging config has environment" "staging" "$staging_config"
    assert_contains "Staging config has TLS enabled" "tls_enabled: true" "$staging_config"
    assert_contains "Staging config has auth required" "auth_required: true" "$staging_config"
    echo "[PASS] Staging config generated successfully"
    PASS=$((PASS + 1))
else
    echo "[FAIL] Staging config not generated"
    FAIL=$((FAIL + 1))
fi
rm -rf "$TEMP_DIR2"

# Test production profile
TEMP_DIR3=$(mktemp -d)
prod_output=$(bash "$SKILL_DIR/scripts/configure.sh" --local --profile production --dir "$TEMP_DIR3" 2>&1 || true)
if [[ -f "$TEMP_DIR3/config.yaml" ]]; then
    prod_config=$(cat "$TEMP_DIR3/config.yaml")
    assert_contains "Production config has environment" "production" "$prod_config"
    assert_contains "Production config has TLS enabled" "tls_enabled: true" "$prod_config"
    assert_contains "Production config has warn log level" "level: warn" "$prod_config"
    echo "[PASS] Production config generated successfully"
    PASS=$((PASS + 1))
else
    echo "[FAIL] Production config not generated"
    FAIL=$((FAIL + 1))
fi
rm -rf "$TEMP_DIR3"

echo ""
echo "--- Edge Case Tests ---"

# Test configure.sh rejects invalid profile
assert_exit_code "configure.sh rejects invalid profile" 1 bash "$SKILL_DIR/scripts/configure.sh" --local --profile nonexistent

# Test rollback.sh rejects missing host without --local
assert_exit_code "rollback.sh fails without host or --local" 1 bash "$SKILL_DIR/scripts/rollback.sh" --timestamp 12345

# Test validate.sh rejects unknown options
assert_exit_code "validate.sh rejects unknown option" 1 bash "$SKILL_DIR/scripts/validate.sh" --unknown

# Test deploy.sh rejects unknown options
assert_exit_code "deploy.sh rejects unknown option" 1 bash "$SKILL_DIR/scripts/deploy.sh" --unknown

# Verify config file permissions after configure
TEMP_DIR4=$(mktemp -d)
bash "$SKILL_DIR/scripts/configure.sh" --local --profile development --dir "$TEMP_DIR4" >/dev/null 2>&1 || true
if [[ -f "$TEMP_DIR4/config.yaml" ]]; then
    perms=$(stat -c '%a' "$TEMP_DIR4/config.yaml" 2>/dev/null || stat -f '%Lp' "$TEMP_DIR4/config.yaml" 2>/dev/null)
    assert_eq "Config file has restricted permissions (600)" "600" "$perms"
fi
rm -rf "$TEMP_DIR4"

# Check security profiles have consistent fields across all profiles
if command -v jq >/dev/null 2>&1; then
    for profile in development staging production; do
        for field in tls_enabled rate_limit_rpm session_timeout_minutes log_level cors_origins auth_required firewall_enabled; do
            if jq "has(\"${field}\")" "$profiles_file" 2>/dev/null | grep -q 'true' || jq ".${profile} | has(\"${field}\")" "$profiles_file" 2>/dev/null | grep -q 'true'; then
                echo "[PASS] $profile profile has field '$field'"
                PASS=$((PASS + 1))
            else
                echo "[FAIL] $profile profile missing field '$field'"
                FAIL=$((FAIL + 1))
            fi
        done
    done
fi

# --- Summary ---
echo ""
echo "========================================="
echo " Results: $PASS passed, $FAIL failed"
echo "========================================="

if [[ "$FAIL" -gt 0 ]]; then
    exit 1
fi
exit 0
