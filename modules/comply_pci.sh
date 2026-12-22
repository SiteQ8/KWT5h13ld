#!/usr/bin/env bash
# PCI DSS v4.0.1, signs on this machine. Sourced by kwt5h13ld.sh
run_comply_pci() {
    title "PCI DSS v4.0.1, signs on this machine"
    local passed=0 failed=0

    # Req 1: Network Security Controls
    log INFO "Req 1: Network Security Controls"
    if iptables -L -n 2>/dev/null | grep -q "Chain" && [[ $(iptables -L -n 2>/dev/null | wc -l) -gt 5 ]]; then
        log SUCCESS "  Firewall rules configured"
        ((passed++))
    else
        log WARNING "  Firewall rules not properly configured"
        ((failed++))
    fi

    # Req 2: Secure Configurations. 2.2.7 encrypts administration over the network
    log INFO "Req 2: Secure Configurations"
    if ! check_dependency "ss"; then
        log INFO "  ss is not on this machine, so Telnet and rlogin were not looked for"
    elif ss -tln 2>/dev/null | awk '{print $4}' | grep -qE ':(23|513)$'; then
        log WARNING "  Telnet or rlogin is listening, and both send a password in clear text (2.2.7)"
        ((failed++))
    else
        log SUCCESS "  Neither Telnet nor rlogin is listening (2.2.7)"
        ((passed++))
    fi

    # Req 3: Protect Stored Account Data
    log INFO "Req 3: Protect Stored Account Data"
    local pan_files
    pan_files=$(grep -rl '[0-9]\{13,16\}' /var /etc /tmp 2>/dev/null | head -5 | wc -l)
    if [[ ${pan_files} -eq 0 ]]; then
        log SUCCESS "  No obvious stored PAN data found"
        ((passed++))
    else
        log WARNING "  ${pan_files} files or more hold 13 to 16 digits in a row, so see whether they are card numbers"
        ((failed++))
    fi

    # Req 5: Anti-Malware
    log INFO "Req 5: Anti-Malware"
    if check_dependency "clamscan" || systemctl is-active clamav-daemon &>/dev/null 2>&1; then
        log SUCCESS "  Anti-malware present"
        ((passed++))
    else
        log WARNING "  No anti-malware detected"
        ((failed++))
    fi

    # Req 8: Identify Users and Authenticate
    log INFO "Req 8: User Identification & Authentication"
    local empty_pass
    empty_pass=$(grep -c "^[^:]*::" /etc/shadow 2>/dev/null || true)
    if [[ ${empty_pass} -eq 0 ]]; then
        log SUCCESS "  No account has an empty password (8.3.1)"
        ((passed++))
    else
        log WARNING "  ${empty_pass} accounts have an empty password (8.3.1)"
        ((failed++))
    fi
    local max_days
    max_days=$(grep "^PASS_MAX_DAYS" /etc/login.defs 2>/dev/null | awk '{print $2}')
    if [[ "${max_days:-99999}" -le 90 ]]; then
        log SUCCESS "  Password expiry set: ${max_days} days"
        ((passed++))
    else
        log WARNING "  Password expiry: ${max_days:-not set} (8.3.9 asks for 90 days where a password is the only factor)"
        ((failed++))
    fi

    # Req 10: Log and Monitor
    log INFO "Req 10: Log and Monitor All Access"
    if [[ -f /var/log/auth.log || -f /var/log/secure ]]; then
        log SUCCESS "  Authentication logging active"
        ((passed++))
    else
        log WARNING "  Authentication log file not found"
        ((failed++))
    fi

    summary "${passed}" "${failed}"
}
