#!/usr/bin/env bash
# ISO 27001, signs on this machine. Sourced by kwt5h13ld.sh
run_comply_iso27001() {
    title "ISO 27001, signs on this machine"
    local passed=0 failed=0

    # A.5 Information Security Policies
    log INFO "A.5 Information Security Policies"
    if [[ -f /etc/issue ]] || [[ -f /etc/issue.net ]] || [[ -f /etc/motd ]]; then
        log SUCCESS "  Login banners/policies present"
        ((passed++))
    else
        log WARNING "  No login banners configured"
        ((failed++))
    fi

    # A.8 Asset Management
    log INFO "A.8 Asset Management"
    log SUCCESS "  System asset info: $(uname -a 2>/dev/null | cut -c1-80)"
    ((passed++))

    # A.9 Access Control
    log INFO "A.9 Access Control"
    local min_pass_len
    min_pass_len=$(grep "^PASS_MIN_LEN" /etc/login.defs 2>/dev/null | awk '{print $2}')
    if [[ "${min_pass_len:-0}" -ge 8 ]]; then
        log SUCCESS "  Minimum password length: ${min_pass_len}"
        ((passed++))
    else
        log WARNING "  Minimum password length: ${min_pass_len:-not set}"
        ((failed++))
    fi

    # A.10 Cryptography
    log INFO "A.10 Cryptography"
    if lsblk -f 2>/dev/null | grep -q "crypto_LUKS"; then
        log SUCCESS "  A disk is encrypted with LUKS"
        ((passed++))
    else
        log WARNING "  No encrypted disk was found"
        ((failed++))
    fi

    # A.12 Operations Security
    log INFO "A.12 Operations Security"
    if systemctl is-active rsyslog &>/dev/null 2>&1 || systemctl is-active syslog-ng &>/dev/null 2>&1; then
        log SUCCESS "  System logging active"
        ((passed++))
    else
        log WARNING "  System logging not running"
        ((failed++))
    fi

    summary "${passed}" "${failed}"
}
