#!/usr/bin/env bash
# Snapshot of the system. Sourced by kwt5h13ld.sh
run_ir_snapshot() {
    local report_file="${OUTPUT_FILE:-${REPORTS_DIR}/ir_snapshot_${TIMESTAMP}.txt}"
    title "Snapshot of the system"

    {
        echo "=== KWT5H13LD SYSTEM SNAPSHOT ==="
        echo "Timestamp: $(date -u '+%Y-%m-%dT%H:%M:%SZ')"
        echo "Hostname: $(hostname)"
        echo "Kernel: $(uname -a)"
        echo ""
        echo "=== RUNNING PROCESSES ==="
        ps auxf 2>/dev/null
        echo ""
        echo "=== NETWORK CONNECTIONS ==="
        ss -tlnpa 2>/dev/null || netstat -tlnpa 2>/dev/null
        echo ""
        echo "=== LISTENING SERVICES ==="
        ss -tlnp 2>/dev/null
        echo ""
        echo "=== MOUNTED FILESYSTEMS ==="
        mount 2>/dev/null
        echo ""
        echo "=== DISK USAGE ==="
        df -h 2>/dev/null
        echo ""
        echo "=== LOGGED IN USERS ==="
        w 2>/dev/null
        echo ""
        echo "=== LAST LOGINS ==="
        last -20 2>/dev/null
        echo ""
        echo "=== CRON JOBS (ROOT) ==="
        crontab -l 2>/dev/null
        echo ""
        echo "=== /etc/crontab ==="
        cat /etc/crontab 2>/dev/null
        echo ""
        echo "=== IPTABLES RULES ==="
        iptables -L -n -v 2>/dev/null
        echo ""
        echo "=== DNS RESOLV.CONF ==="
        cat /etc/resolv.conf 2>/dev/null
        echo ""
        echo "=== HOSTS FILE ==="
        cat /etc/hosts 2>/dev/null
        echo ""
        echo "=== ENVIRONMENT ==="
        env 2>/dev/null
    } > "${report_file}" 2>&1
    chmod 600 "${report_file}"

    log WARNING "The snapshot holds the environment variables, which can carry passwords and keys. Keep it safe"
    echo ""
    echo "Report: ${report_file}"
}
