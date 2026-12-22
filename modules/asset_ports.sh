#!/usr/bin/env bash
# Ports and services. Sourced by kwt5h13ld.sh
run_asset_ports() {
    local report_file="${OUTPUT_FILE:-${REPORTS_DIR}/asset_ports_${TIMESTAMP}.txt}"
    title "Ports and services"

    {
        echo "=== LISTENING TCP PORTS ==="
        ss -tlnp 2>/dev/null | table
        echo ""
        echo "=== LISTENING UDP PORTS ==="
        ss -ulnp 2>/dev/null | table
        echo ""
        echo "=== ESTABLISHED CONNECTIONS ==="
        ss -tnp state established 2>/dev/null | table
        echo ""
        echo "=== PORT-TO-PROCESS MAPPING ==="
        ss -tlnp 2>/dev/null | awk 'NR>1{print $4, $6}' | while read -r addr proc; do
            echo "  ${addr}  ${proc}"
        done
    } | tee "${report_file}"

    echo ""
    echo "Report: ${report_file}"
}
