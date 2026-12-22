#!/usr/bin/env bash
# Connections. Sourced by kwt5h13ld.sh
run_ir_connections() {
    title "Connections"

    log INFO "Established connections:"
    ss -tnp state established 2>/dev/null | table | while read -r line; do echo -e "    ${line}"; done

    log INFO ""
    log INFO "Listening services:"
    ss -tlnp 2>/dev/null | table | while read -r line; do echo -e "    ${line}"; done

    log INFO ""
    log INFO "Connection state summary:"
    ss -s 2>/dev/null | while read -r line; do echo -e "    ${line}"; done

    log INFO ""
    # the usual port is on this side when somebody came in, and on the other side when this machine went out
    log INFO "Connections with no usual port on either side:"
    ss -tnp 2>/dev/null | awk '$1 == "ESTAB" && $4 !~ /:(443|80|53|22)$/ && $5 !~ /:(443|80|53|22)$/' | while read -r line; do
        echo -e "    ${YELLOW}${line}${NC}"
    done

    log INFO ""
    log INFO "DNS server configuration:"
    cat /etc/resolv.conf 2>/dev/null | grep nameserver | while read -r line; do echo -e "    ${line}"; done

    echo ""
}
