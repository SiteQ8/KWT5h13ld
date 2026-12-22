#!/usr/bin/env bash
# Linux hardening. Sourced by kwt5h13ld.sh

run_harden_linux() {
    
    title "Linux hardening"

    local passed=0 failed=0
    # 1. Filesystem Configuration
    log INFO "Filesystem Configuration"

    # 1.1 Check /tmp mount
    if mount | grep -q " /tmp "; then
        log SUCCESS "  /tmp is a separate partition"
        ((passed++))
    else
        log WARNING "  /tmp is not a separate partition"
        ((failed++))
    fi

    # 1.2 Check noexec on /tmp
    if mount | grep " /tmp " | grep -q "noexec"; then
        log SUCCESS "  /tmp has noexec option set"
        ((passed++))
    else
        log WARNING "  /tmp does not have noexec option"
        ((failed++))
    fi

    # 1.3 Check /var mount
    if mount | grep -q " /var "; then
        log SUCCESS "  /var is a separate partition"
        ((passed++))
    else
        log WARNING "  /var is not a separate partition"
        ((failed++))
    fi

    # 1.4 Sticky bit on world-writable dirs
    local sticky_missing
    sticky_missing=$(df --local -P 2>/dev/null | awk '{if (NR!=1) print $6}' | xargs -I '{}' find '{}' -xdev -type d \( -perm -0002 -a ! -perm -1000 \) 2>/dev/null | head -20)
    if [[ -z "${sticky_missing}" ]]; then
        log SUCCESS "  All world-writable directories have sticky bit"
        ((passed++))
    else
        log WARNING "  World-writable dirs without sticky bit found"
        ((failed++))
    fi

    # 2. Software Updates
    log INFO "Software & Patch Management"

    if check_dependency "apt"; then
        local updates
        updates=$(apt list --upgradable 2>/dev/null | grep -c "upgradable" || true)
        if [[ "${updates}" -eq 0 ]]; then
            log SUCCESS "  System is up to date (apt)"
            ((passed++))
        else
            log WARNING "  ${updates} packages need updating"
            ((failed++))
        fi
    elif check_dependency "yum"; then
        local yum_updates
        yum_updates=$(yum check-update --quiet 2>/dev/null | wc -l || true)
        if [[ "${yum_updates}" -eq 0 ]]; then
            log SUCCESS "  System is up to date (yum)"
            ((passed++))
        else
            log WARNING "  ${yum_updates} packages need updating"
            ((failed++))
        fi
    fi

    # 3. Boot Security
    log INFO "Boot Security"

    if [[ -f /boot/grub/grub.cfg || -f /boot/grub2/grub.cfg ]]; then
        local grub_file="/boot/grub/grub.cfg"
        [[ -f /boot/grub2/grub.cfg ]] && grub_file="/boot/grub2/grub.cfg"
        local grub_perms
        grub_perms=$(stat -c "%a" "${grub_file}" 2>/dev/null || echo "unknown")
        if [[ "${grub_perms}" == "400" || "${grub_perms}" == "600" ]]; then
            log SUCCESS "  GRUB config permissions: ${grub_perms}"
            ((passed++))
        else
            log WARNING "  GRUB config permissions too open: ${grub_perms} (should be 400/600)"
            ((failed++))
        fi
    fi

    # 4. Process Security
    log INFO "Process Security"

    # Core dump restrictions
    if grep -q "hard core 0" /etc/security/limits.conf 2>/dev/null || grep -rq "hard core 0" /etc/security/limits.d/ 2>/dev/null; then
        log SUCCESS "  Core dumps are restricted"
        ((passed++))
    else
        log WARNING "  Core dumps are not restricted"
        ((failed++))
    fi

    # ASLR
    local aslr
    aslr=$(cat /proc/sys/kernel/randomize_va_space 2>/dev/null)
    if [[ "${aslr}" == "2" ]]; then
        log SUCCESS "  ASLR is fully enabled (${aslr})"
        ((passed++))
    else
        log WARNING "  ASLR is not fully enabled (value: ${aslr}, should be 2)"
        ((failed++))
    fi

    # 5. Network Parameters
    log INFO "Network Parameters"

    local sysctl_checks=(
        "net.ipv4.ip_forward:0:IP forwarding disabled"
        "net.ipv4.conf.all.send_redirects:0:ICMP redirects disabled"
        "net.ipv4.conf.all.accept_source_route:0:Source routing disabled"
        "net.ipv4.conf.all.accept_redirects:0:ICMP redirect acceptance disabled"
        "net.ipv4.conf.all.log_martians:1:Martian packet logging enabled"
        "net.ipv4.icmp_echo_ignore_broadcasts:1:Broadcast ICMP ignored"
        "net.ipv4.tcp_syncookies:1:SYN cookies enabled"
    )

    for check in "${sysctl_checks[@]}"; do
        IFS=':' read -r param expected desc <<< "${check}"
        local actual
        actual=$(sysctl -n "${param}" 2>/dev/null || echo "unavailable")
        if [[ "${actual}" == "${expected}" ]]; then
            log SUCCESS "  ${desc} (${param}=${actual})"
            ((passed++))
        else
            log WARNING "  ${desc}: ${param}=${actual} (expected ${expected})"
            ((failed++))
        fi
    done

    # 6. File Permissions
    log INFO "Critical File Permissions"

    local perm_checks=(
        "/etc/passwd:644"
        "/etc/shadow:640"
        "/etc/group:644"
        "/etc/gshadow:640"
        "/etc/crontab:600"
    )

    for check in "${perm_checks[@]}"; do
        IFS=':' read -r filepath expected_perm <<< "${check}"
        if [[ -f "${filepath}" ]]; then
            local actual_perm
            actual_perm=$(stat -c "%a" "${filepath}" 2>/dev/null)
            if [[ "${actual_perm}" -le "${expected_perm}" ]]; then
                log SUCCESS "  ${filepath} permissions: ${actual_perm}"
                ((passed++))
            else
                log WARNING "  ${filepath} permissions: ${actual_perm} (max ${expected_perm})"
                ((failed++))
            fi
        fi
    done

    # 7. User Accounts
    log INFO "User Account Security"

    # Check for UID 0 accounts besides root
    local uid0_accounts
    uid0_accounts=$(awk -F: '($3 == 0 && $1 != "root") { print $1 }' /etc/passwd 2>/dev/null)
    if [[ -z "${uid0_accounts}" ]]; then
        log SUCCESS "  No non-root accounts with UID 0"
        ((passed++))
    else
        log WARNING "  Non-root UID 0 accounts: ${uid0_accounts}"
        ((failed++))
    fi

    # Empty password check
    local empty_pass
    empty_pass=$(awk -F: '($2 == "" ) { print $1 }' /etc/shadow 2>/dev/null)
    if [[ -z "${empty_pass}" ]]; then
        log SUCCESS "  No accounts with empty passwords"
        ((passed++))
    else
        log WARNING "  Accounts with empty passwords: ${empty_pass}"
        ((failed++))
    fi

    # Root login path
    if grep -q "^PermitRootLogin no" /etc/ssh/sshd_config 2>/dev/null; then
        log SUCCESS "  Direct root SSH login is disabled"
        ((passed++))
    else
        log WARNING "  Direct root SSH login may be permitted"
        ((failed++))
    fi

    summary "${passed}" "${failed}"
}
