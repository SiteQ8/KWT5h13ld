#!/usr/bin/env bash
# CIS Controls v8.1, signs on this machine. Sourced by kwt5h13ld.sh

run_comply_cis() {
    title "CIS Controls v8.1, signs on this machine"
    local passed=0 failed=0

    # CIS Control 1: Inventory and Control of Enterprise Assets
    log INFO "CIS Control 1: Inventory and Control of Enterprise Assets"
    local hw_inv
    hw_inv=$(lshw -short 2>/dev/null || dmidecode -t system 2>/dev/null || echo "")
    if [[ -n "${hw_inv}" ]]; then
        log SUCCESS "  Hardware inventory retrievable"
        ((passed++))
    else
        log WARNING "  Cannot retrieve hardware inventory"
        ((failed++))
    fi

    # CIS Control 2: Inventory and Control of Software Assets
    log INFO "CIS Control 2: Inventory and Control of Software Assets"
    local pkg_mgr=""
    check_dependency "dpkg" && pkg_mgr="dpkg -l"
    check_dependency "rpm" && pkg_mgr="rpm -qa"
    if [[ -n "${pkg_mgr}" ]]; then
        local pkg_count
        pkg_count=$(${pkg_mgr} 2>/dev/null | wc -l)
        log SUCCESS "  Software inventory available (${pkg_count} packages)"
        ((passed++))
    else
        log WARNING "  Cannot enumerate installed software"
        ((failed++))
    fi

    # CIS Control 3: Data Protection
    log INFO "CIS Control 3: Data Protection"
    if check_dependency "cryptsetup"; then
        local luks_devs
        luks_devs=$(lsblk -f 2>/dev/null | grep -c "crypto_LUKS" || true)
        if [[ ${luks_devs} -gt 0 ]]; then
            log SUCCESS "  Disk encryption detected (${luks_devs} LUKS volumes)"
            ((passed++))
        else
            log WARNING "  No disk encryption detected"
            ((failed++))
        fi
    else
        log WARNING "  cryptsetup not available for encryption check"
        ((failed++))
    fi

    # CIS Control 4: Secure Configuration of Enterprise Assets and Software
    log INFO "CIS Control 4: Secure Configuration of Enterprise Assets and Software"
    local secure_configs=0
    grep -q "^PermitRootLogin no" /etc/ssh/sshd_config 2>/dev/null && ((secure_configs++))
    [[ $(sysctl -n kernel.randomize_va_space 2>/dev/null) == "2" ]] && ((secure_configs++))
    grep -q "hard core 0" /etc/security/limits.conf 2>/dev/null && ((secure_configs++))
    if [[ ${secure_configs} -ge 2 ]]; then
        log SUCCESS "  Baseline secure configuration detected (${secure_configs}/3 checks)"
        ((passed++))
    else
        log WARNING "  Secure configuration gaps found (${secure_configs}/3 checks)"
        ((failed++))
    fi

    # CIS Control 5: Account Management. Safeguard 5.3 disables an account after 45 days without use.
    # Only accounts of people are counted: a number of 1000 or more and a shell that lets them in.
    log INFO "CIS Control 5: Account Management"
    local last="lastlog" dormant
    check_dependency "lastlog2" && last="lastlog2"
    if check_dependency "${last}"; then
        dormant=$(comm -12 <("${last}" -b 45 2>/dev/null | awk 'NR>1 {print $1}' | sort) \
                           <(getent passwd | awk -F: '$3>=1000 && $7!~/(nologin|false)$/ {print $1}' | sort) | paste -sd' ' -)
        if [[ -z "${dormant}" ]]; then
            log SUCCESS "  No account went 45 days without a sign in"
            ((passed++))
        else
            log WARNING "  No sign in for 45 days, so see whether to disable: ${dormant}"
            ((failed++))
        fi
    else
        log INFO "  lastlog is not on this machine, so unused accounts were not looked for"
    fi

    # CIS Control 6: Access Control Management
    log INFO "CIS Control 6: Access Control Management"
    local sudo_users
    sudo_users=$(cat /etc/sudoers.d/* 2>/dev/null | grep -c "^[^#]")
    local wheel_members
    wheel_members=$(getent group sudo wheel 2>/dev/null | cut -d: -f4 | tr ',' '\n' | grep -c .)
    log INFO "  Sudoers entries: ${sudo_users} | Members of sudo and wheel: ${wheel_members}"
    if [[ ${wheel_members} -le 5 ]]; then
        log SUCCESS "  Few accounts have privileged access: ${wheel_members}"
        ((passed++))
    else
        log WARNING "  ${wheel_members} users have sudo, review for least privilege"
        ((failed++))
    fi

    # CIS Control 8: Audit Log Management
    log INFO "CIS Control 8: Audit Log Management"
    if systemctl is-active auditd &>/dev/null 2>&1 || [[ -f /var/log/audit/audit.log ]]; then
        log SUCCESS "  Audit logging (auditd) is active"
        ((passed++))
    else
        log WARNING "  Audit logging (auditd) is not active"
        ((failed++))
    fi

    # CIS Control 10: Malware Defenses
    log INFO "CIS Control 10: Malware Defenses"
    if check_dependency "clamscan" || check_dependency "clamd" || systemctl is-active clamav-daemon &>/dev/null 2>&1; then
        log SUCCESS "  Anti-malware (ClamAV) detected"
        ((passed++))
    else
        log WARNING "  No anti-malware solution detected"
        ((failed++))
    fi

    summary "${passed}" "${failed}"
}
