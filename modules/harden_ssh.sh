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

    # Old ciphers and MACs that the server offers, by name
    offered() { { [[ -n "${effective}" ]] && echo "${effective}" || cat "${sshd_config}"; } | awk -v p="$1" 'tolower($1) == p {print $2; exit}' | tr ',' '\n'; }
    local weak
    weak=$(offered ciphers | grep -iE '^(3des|blowfish|cast128|arcfour|des)|-cbc' | paste -sd, - | sed 's/,/, /g')
    if [[ -z "${weak}" ]]; then
        log SUCCESS "  No old cipher is offered"
        ((passed++))
    else
        log WARNING "  Old ciphers are offered: ${weak}"
        ((failed++))
    fi
    weak=$(offered macs | grep -iE 'md5|sha1|umac-64|ripemd' | paste -sd, - | sed 's/,/, /g')
    if [[ -n "${weak}" ]]; then
        log WARNING "  Old MACs are offered: ${weak}"
        ((failed++))
    elif [[ -z "$(offered macs)" ]]; then
        # without root nobody can say what the server offers when the file has no MACs line, and its defaults hold old ones
        log INFO "  The file has no MACs line. Run it as root to see what the server offers"
    else
        log SUCCESS "  No old MAC is offered"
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
