#!/usr/bin/env bash
# ISO/IEC 27001:2022, signs on this machine. Sourced by kwt5h13ld.sh
run_comply_iso27001() {
    title "ISO/IEC 27001:2022, signs on this machine"
    local passed=0 failed=0

    # A.5.9 Inventory of information and other associated assets. The machine itself, so nothing to pass or fail
    log INFO "A.5.9 Inventory of information and other associated assets"
    log INFO "  This machine: $(uname -a 2>/dev/null | cut -c1-80)"

    # A.5.17 Authentication information
    log INFO "A.5.17 Authentication information"
    local min_len
    min_len=$(cat /etc/security/pwquality.conf /etc/security/pwquality.conf.d/*.conf 2>/dev/null | awk -F'[= \t]+' '$1 == "minlen" {v=$2} END {print v}')
    [[ -n "${min_len}" ]] || min_len=$(awk '$1 == "PASS_MIN_LEN" {print $2; exit}' /etc/login.defs 2>/dev/null)
    if [[ "${min_len:-0}" -ge 8 ]]; then
        log SUCCESS "  Minimum password length: ${min_len}"
        ((passed++))
    else
        log WARNING "  Minimum password length: ${min_len:-not set}"
        ((failed++))
    fi

    # A.8.5 Secure authentication
    log INFO "A.8.5 Secure authentication"
    local banner
    banner=$(awk 'tolower($1) == "banner" {print $2; exit}' /etc/ssh/sshd_config 2>/dev/null)
    if grep -qiE 'authori[sz]ed|permission|monitored' /etc/issue /etc/issue.net "${banner:-/etc/issue}" 2>/dev/null; then
        log SUCCESS "  A notice before sign in says who may use the system"
        ((passed++))
    else
        log WARNING "  No notice before sign in says that only authorized users may use the system"
        ((failed++))
    fi

    # A.8.15 Logging
    log INFO "A.8.15 Logging"
    if systemctl is-active rsyslog &>/dev/null 2>&1 || systemctl is-active syslog-ng &>/dev/null 2>&1; then
        log SUCCESS "  System logging active"
        ((passed++))
    else
        log WARNING "  System logging not running"
        ((failed++))
    fi

    # A.8.24 Use of cryptography
    log INFO "A.8.24 Use of cryptography"
    if lsblk -f 2>/dev/null | grep -q "crypto_LUKS"; then
        log SUCCESS "  A disk is encrypted with LUKS"
        ((passed++))
    else
        log WARNING "  No encrypted disk was found"
        ((failed++))
    fi

    summary "${passed}" "${failed}"
}
