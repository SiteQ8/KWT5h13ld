#!/usr/bin/env bash
# Firewall. Sourced by kwt5h13ld.sh

run_net_firewall() {
    title "Firewall"

    local passed=0 failed=0

    # One firewall is enough, whichever of the four it is
    local on installed=""
    on="$(firewall_on)"
    for tool in ufw firewall-cmd nft iptables; do check_dependency "${tool}" && installed+="${installed:+, }${tool}"; done
    if [[ -n "${on}" ]]; then
        log SUCCESS "What comes in is filtered, by ${on}"
        ((passed++))
    else
        log WARNING "Nothing filters what comes in. Installed: ${installed:-none of ufw, firewalld, nftables and iptables}"
        ((failed++))
    fi
    if [[ "${on}" != "ufw" ]] && check_dependency "ufw"; then log INFO "ufw is installed and switched off"; fi

    if check_dependency "iptables"; then
        # Default policies
        local chain policy
        for chain in INPUT FORWARD; do
            policy=$(iptables -S "${chain}" 2>/dev/null | awk '$1 == "-P" {print $3; exit}')
            if [[ "${policy}" == "DROP" || "${policy}" == "REJECT" ]]; then
                log SUCCESS "What no rule names is dropped in ${chain}"
                ((passed++))
            elif [[ -n "${policy}" ]]; then
                log WARNING "What no rule names is let through in ${chain}: the policy is ${policy}, should be DROP"
                ((failed++))
            fi
        done

        # Rules with no condition but the protocol let everybody in
        local open_rules
        open_rules=$(iptables -S INPUT 2>/dev/null | grep -cE '^-A INPUT( -p (tcp|udp|all))? -j ACCEPT$' || true)
        if [[ ${open_rules} -eq 0 ]]; then
            log SUCCESS "No rule of iptables lets everything in"
            ((passed++))
        else
            log WARNING "${open_rules} rules of iptables let everything in, whoever it comes from"
            ((failed++))
        fi
    fi

    log INFO ""
    log INFO "The rules, for you to read"
    case "${on}" in
        ufw)       ufw status verbose 2>/dev/null ;;
        firewalld) firewall-cmd --list-all 2>/dev/null ;;
        nftables)  nft list ruleset 2>/dev/null ;;
        *)         iptables -S 2>/dev/null ;;
    esac | head -50 | while IFS= read -r line; do echo -e "    ${GRAY}${line}${NC}"; done

    summary "${passed}" "${failed}"
}
