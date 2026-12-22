#!/usr/bin/env bash
# Firewall. Sourced by kwt5h13ld.sh

run_net_firewall() {
    title "Firewall"

    local passed=0 failed=0

    # Check if firewall is active
    local fw_active=false
    if check_dependency "ufw"; then
        local ufw_status
        ufw_status=$(ufw status 2>/dev/null | head -1)
        if echo "${ufw_status}" | grep -qi "active"; then
            log SUCCESS "UFW firewall is active"
            ((passed++)); fw_active=true
            ufw status verbose 2>/dev/null | while read -r line; do echo -e "    ${line}"; done
        else
            log WARNING "UFW is installed but NOT active"
            ((failed++))
        fi
    fi

    if check_dependency "iptables"; then
        log INFO ""
        log INFO "iptables rules:"
        local rule_count
        rule_count=$(iptables -L -n 2>/dev/null | grep -c "^[A-Z]" || true)
        if [[ ${rule_count} -gt 3 ]]; then
            log SUCCESS "iptables has ${rule_count} chains configured"
            ((passed++)); fw_active=true
        else
            [[ "${fw_active}" == false ]] && log WARNING "iptables has minimal configuration"
            ((failed++))
        fi
        iptables -L -n -v 2>/dev/null | head -50 | while read -r line; do echo -e "    ${GRAY}${line}${NC}"; done
    fi

    if check_dependency "nft"; then
        log INFO ""
        log INFO "nftables ruleset:"
        local nft_rules
        nft_rules=$(nft list ruleset 2>/dev/null | wc -l)
        if [[ ${nft_rules} -gt 2 ]]; then
            log SUCCESS "nftables has ${nft_rules} lines of rules"
            ((passed++)); fw_active=true
        fi
    fi

    # Default policy check
    local input_policy
    input_policy=$(iptables -L INPUT 2>/dev/null | head -1 | awk '{print $4}' | tr -d ')')
    if [[ "${input_policy}" == "DROP" || "${input_policy}" == "REJECT" ]]; then
        log SUCCESS "Default INPUT policy is ${input_policy}"
        ((passed++))
    else
        log WARNING "Default INPUT policy is ${input_policy:-ACCEPT} (should be DROP)"
        ((failed++))
    fi

    local forward_policy
    forward_policy=$(iptables -L FORWARD 2>/dev/null | head -1 | awk '{print $4}' | tr -d ')')
    if [[ "${forward_policy}" == "DROP" || "${forward_policy}" == "REJECT" ]]; then
        log SUCCESS "Default FORWARD policy is ${forward_policy}"
        ((passed++))
    else
        log WARNING "Default FORWARD policy is ${forward_policy:-ACCEPT} (should be DROP)"
        ((failed++))
    fi

    # Check for overly permissive rules
    local any_any_rules
    any_any_rules=$(iptables -L -n 2>/dev/null | grep -c "0.0.0.0/0.*0.0.0.0/0.*ACCEPT" || true)
    if [[ ${any_any_rules} -le 2 ]]; then
        log SUCCESS "Limited any-to-any ACCEPT rules (${any_any_rules})"
        ((passed++))
    else
        log WARNING "Multiple any-to-any ACCEPT rules (${any_any_rules}), review for least privilege"
        ((failed++))
    fi

    summary "${passed}" "${failed}"
}
