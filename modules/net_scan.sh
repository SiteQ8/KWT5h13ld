#!/usr/bin/env bash
# Network and open services. Sourced by kwt5h13ld.sh

run_net_scan() {
    local report_file="${OUTPUT_FILE:-${REPORTS_DIR}/net_scan_${TIMESTAMP}.txt}"
    title "Network and open services"

    local target="${TARGET:-}"
    if [[ -z "${target}" ]]; then
        local default_gw subnet
        default_gw=$(ip route 2>/dev/null | grep default | awk '{print $3}' | head -1)
        subnet=$(ip -o -f inet addr show 2>/dev/null | awk '/scope global/{print $4}' | head -1)
        target="${subnet:-${default_gw:-127.0.0.1}}"
        log INFO "No target was given, so this is the local subnet: ${target}"
    fi

    {
        echo "=== INTERFACES ==="
        ip -br addr 2>/dev/null
        echo ""
        echo "=== KNOWN HOSTS (ARP) ==="
        ip neigh 2>/dev/null
        echo ""
        echo "=== OPEN SERVICES ON ${target} ==="
        if check_dependency "nmap"; then
            nmap -sV -sC --top-ports 1000 -T4 "${target}" 2>/dev/null
        else
            echo "nmap is not installed, so only 23 common ports of the first address are tried."
            local host="${target%%/*}" port
            for port in 21 22 23 25 53 80 110 143 443 445 993 995 1433 1521 3306 3389 5432 5900 6379 8080 8443 9200 27017; do
                timeout 1 bash -c "echo > /dev/tcp/${host}/${port}" 2>/dev/null && echo "${port}/tcp open"
            done
        fi
        echo ""
        echo "=== LISTENING ON THIS MACHINE ==="
        ss -tlnp 2>/dev/null
    } | tee "${report_file}"

    echo ""
    echo "Report: ${report_file}"
}
