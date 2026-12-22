#!/usr/bin/env bash
# TLS of a server. Sourced by kwt5h13ld.sh

run_net_tls() {
    title "TLS of a server"

    local target="${TARGET:-localhost}"
    local port=443
    [[ "${target}" == *:* ]] && port="${target##*:}" && target="${target%%:*}"
    local passed=0 failed=0

    if ! check_dependency "openssl"; then
        log ERROR "OpenSSL not available"
        return 1
    fi

    # Certificate details
    log INFO "Connecting to ${target}:${port}..."
    local cert_info
    cert_info=$(echo | openssl s_client -connect "${target}:${port}" -servername "${target}" 2>/dev/null)
    
    if [[ -z "${cert_info}" ]]; then
        log ERROR "Could not connect to ${target}:${port}"
        return 1
    fi

    # Certificate expiry
    local expiry
    expiry=$(echo "${cert_info}" | openssl x509 -noout -enddate 2>/dev/null | cut -d= -f2)
    if [[ -n "${expiry}" ]]; then
        local exp_epoch
        exp_epoch=$(date -d "${expiry}" +%s 2>/dev/null || date -j -f "%b %d %T %Y %Z" "${expiry}" +%s 2>/dev/null)
        local now_epoch
        now_epoch=$(date +%s)
        local days_left=$(( (exp_epoch - now_epoch) / 86400 ))
        if [[ ${days_left} -gt 30 ]]; then
            log SUCCESS "Certificate expires in ${days_left} days (${expiry})"
            ((passed++))
        elif [[ ${days_left} -gt 0 ]]; then
            log WARNING "Certificate expires in ${days_left} days, so renew it soon"
            ((failed++))
        else
            log WARNING "The certificate expired $(( -days_left )) days ago"
            ((failed++))
        fi
    fi

    # Key size
    local key_size
    key_size=$(echo "${cert_info}" | openssl x509 -noout -text 2>/dev/null | grep "Public-Key:" | grep -oP '\d+')
    if [[ -n "${key_size}" && "${key_size}" -ge 2048 ]]; then
        log SUCCESS "Key size: ${key_size} bits"
        ((passed++))
    else
        log WARNING "Key size: ${key_size:-unknown} bits (minimum 2048 recommended)"
        ((failed++))
    fi

    # Protocol versions. The local openssl may be too new to speak the old ones, and then it says so
    local entry proto name answer legacy
    for entry in "ssl3|SSL 3.0" "tls1|TLS 1.0" "tls1_1|TLS 1.1" "tls1_2|TLS 1.2" "tls1_3|TLS 1.3"; do
        IFS='|' read -r proto name <<< "${entry}"
        legacy=(); [[ "${proto}" == tls1_[23] ]] || legacy=(-cipher 'DEFAULT:@SECLEVEL=0')
        answer=$(echo | openssl s_client -connect "${target}:${port}" -servername "${target}" "-${proto}" "${legacy[@]}" 2>&1)
        if grep -qiE "unknown option|no protocols available|null ssl method" <<< "${answer}"; then
            log INFO "${name} cannot be tried with the openssl of this machine"
        elif grep -q "Cipher is [A-Z0-9]" <<< "${answer}"; then
            if [[ "${proto}" == tls1_[23] ]]; then
                log SUCCESS "The server speaks ${name}"; ((passed++))
            else
                log WARNING "The server still accepts ${name}"; ((failed++))
            fi
        elif [[ "${proto}" == tls1_[23] ]]; then
            log WARNING "The server does not speak ${name}"; ((failed++))
        else
            log SUCCESS "The server refuses ${name}"; ((passed++))
        fi
    done

    # Old and broken ciphers, tried over TLS 1.2 because 1.3 has none
    if echo | openssl s_client -connect "${target}:${port}" -servername "${target}" -tls1_2 -cipher 'NULL:EXPORT:LOW:DES:RC4:MD5:@SECLEVEL=0' 2>/dev/null | grep -q "Cipher is [A-Z0-9]"; then
        log WARNING "The server accepts a weak cipher"
        ((failed++))
    else
        log SUCCESS "The server refuses the weak ciphers"
        ((passed++))
    fi

    summary "${passed}" "${failed}"
}
