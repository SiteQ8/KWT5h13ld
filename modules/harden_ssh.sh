#!/usr/bin/env bash
# SSH server. Sourced by kwt5h13ld.sh

run_harden_ssh() {
    local sshd_config="/etc/ssh/sshd_config"
    
    title "SSH server"

    local passed=0 failed=0

    if [[ ! -f "${sshd_config}" ]]; then
        log ERROR "SSH config not found at ${sshd_config}"
        return 1
    fi

    # what the server really uses, defaults included. Only root can ask for it, so the file is the second choice
    local effective
    effective="$(sshd -T 2>/dev/null || true)"
    [[ -n "${effective}" ]] || log INFO "Read from ${sshd_config}. As root the defaults of the server are read as well"

    # wanted is one value, two with a bar between them, or max:N for a number from 1 to N
    check_ssh_param() {
        local param="$1" wanted="$2" desc="$3" actual ok=1
        actual=$( { [[ -n "${effective}" ]] && echo "${effective}" || cat "${sshd_config}"; } | awk -v p="${param,,}" 'tolower($1) == p {print tolower($2); exit}')
        if [[ "${wanted}" == max:* ]]; then
            [[ "${actual}" =~ ^[0-9]+$ && "${actual}" -ge 1 && "${actual}" -le "${wanted#max:}" ]] && ok=0
        elif [[ -n "${actual}" && "|${wanted}|" == *"|${actual}|"* ]]; then
            ok=0
        fi
        if [[ ${ok} -eq 0 ]]; then
            log SUCCESS "${desc} (${param} ${actual})"
            ((passed++))
        else
            wanted="${wanted/max:/at most }"
            log WARNING "${desc}: ${param} is ${actual:-not in the file}, should be ${wanted//|/ or }"
            ((failed++))
        fi
    }

    check_ssh_param "PermitRootLogin" "no" "Root cannot sign in"
    check_ssh_param "PasswordAuthentication" "no" "Keys only, no passwords"
    check_ssh_param "PermitEmptyPasswords" "no" "Empty passwords are refused"
    check_ssh_param "X11Forwarding" "no" "X11 forwarding is off"
    check_ssh_param "MaxAuthTries" "max:4" "Few tries for each connection"
    check_ssh_param "ClientAliveInterval" "max:300" "Idle sessions are asked for a sign of life"
    check_ssh_param "ClientAliveCountMax" "max:3" "Idle sessions are closed"
    check_ssh_param "LoginGraceTime" "max:60" "Little time to sign in"
    check_ssh_param "AllowAgentForwarding" "no" "Agent forwarding is off"
    check_ssh_param "AllowTcpForwarding" "no" "TCP forwarding is off"
    check_ssh_param "UsePAM" "yes" "PAM is used"
    check_ssh_param "StrictModes" "yes" "File permissions are checked at sign in"
    check_ssh_param "LogLevel" "verbose|info" "Sign ins are logged"

    # Check SSH key permissions
    local ssh_key_perms_ok=true
    for key_file in /etc/ssh/ssh_host_*_key; do
        if [[ -f "${key_file}" ]]; then
            local perms
            perms=$(stat -c "%a" "${key_file}" 2>/dev/null)
            if [[ "${perms}" != "600" && "${perms}" != "400" ]]; then
                log WARNING "  Host key ${key_file} has permissions ${perms} (should be 600)"
                ssh_key_perms_ok=false
            fi
        fi
    done
    if ${ssh_key_perms_ok}; then
        log SUCCESS "  SSH host key permissions are secure"
        ((passed++))
    else
        ((failed++))
    fi

    # Check for weak ciphers
    local weak_ciphers=("3des-cbc" "aes128-cbc" "aes192-cbc" "aes256-cbc" "blowfish-cbc" "cast128-cbc")
    local configured_ciphers
    configured_ciphers=$( { [[ -n "${effective}" ]] && echo "${effective}" || cat "${sshd_config}"; } | awk 'tolower($1) == "ciphers" {print $2; exit}')
    local weak_found=false
    if [[ -n "${configured_ciphers}" ]]; then
        for wc in "${weak_ciphers[@]}"; do
            if echo "${configured_ciphers}" | grep -qi "${wc}"; then
                weak_found=true
                break
            fi
        done
    fi
    if ! ${weak_found}; then
        log SUCCESS "  No weak ciphers configured"
        ((passed++))
    else
        log WARNING "  Weak CBC ciphers detected in configuration"
        ((failed++))
    fi

    # Check for weak MACs
    local configured_macs
    configured_macs=$( { [[ -n "${effective}" ]] && echo "${effective}" || cat "${sshd_config}"; } | awk 'tolower($1) == "macs" {print $2; exit}')
    if [[ -n "${configured_macs}" ]]; then
        if echo "${configured_macs}" | grep -qi "md5\|sha1[^-]"; then
            log WARNING "  Weak MACs (MD5/SHA1) detected"
            ((failed++))
        else
            log SUCCESS "  MAC algorithms are secure"
            ((passed++))
        fi
    else
        log SUCCESS "  MACs: the defaults of the server"
        ((passed++))
    fi

    # Check authorized_keys file permissions
    local auth_issues=0
    while IFS=: read -r user _ _ _ _ home _; do
        local ak="${home}/.ssh/authorized_keys"
        if [[ -f "${ak}" ]]; then
            local ak_perms
            ak_perms=$(stat -c "%a" "${ak}" 2>/dev/null)
            if [[ "${ak_perms}" != "600" && "${ak_perms}" != "400" && "${ak_perms}" != "644" ]]; then
                log WARNING "  ${ak} has permissive permissions: ${ak_perms}"
                ((auth_issues++))
            fi
        fi
    done < /etc/passwd 2>/dev/null
    if [[ ${auth_issues} -eq 0 ]]; then
        log SUCCESS "  authorized_keys file permissions are secure"
        ((passed++))
    else
        ((failed++))
    fi

    summary "${passed}" "${failed}"
}
