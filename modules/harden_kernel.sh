#!/usr/bin/env bash
# Kernel settings. Sourced by kwt5h13ld.sh

run_harden_kernel() {
    title "Kernel settings"

    local passed=0 failed=0

    # Kernel security parameters
    # setting | value | what it does
    local kernel_params=(
        "kernel.dmesg_restrict|1|Restrict dmesg access"
        "kernel.kptr_restrict|2|Restrict kernel pointer exposure"
        "kernel.yama.ptrace_scope|1|Restrict ptrace access"
        "kernel.sysrq|0|Magic SysRq disabled"
        "kernel.core_uses_pid|1|Core dumps use PID naming"
        "kernel.randomize_va_space|2|Full ASLR enabled"
        "kernel.panic|60|Auto-reboot on panic"
        "kernel.panic_on_oops|1|Panic on oops"
        "fs.suid_dumpable|0|SUID core dumps disabled"
        "fs.protected_hardlinks|1|Hardlink protection enabled"
        "fs.protected_symlinks|1|Symlink protection enabled"
        "net.core.bpf_jit_harden|2|BPF JIT hardened"
        "net.ipv4.conf.all.rp_filter|1|Reverse path filtering"
        "net.ipv4.conf.default.rp_filter|1|Default reverse path filtering"
        "net.ipv6.conf.all.accept_ra|0|IPv6 router advertisements disabled"
        "net.ipv4.tcp_timestamps|0|TCP timestamps disabled"
    )

    local row param expected desc actual
    for row in "${kernel_params[@]}"; do
        IFS='|' read -r param expected desc <<< "${row}"
        actual=$(sysctl -n "${param}" 2>/dev/null)
        if [[ -z "${actual}" ]]; then
            log INFO "${desc}: this kernel does not have ${param}"
        elif [[ "${actual}" == "${expected}" ]]; then
            log SUCCESS "${desc} (${param} = ${actual})"
            ((passed++))
        else
            log WARNING "${desc}: ${param} is ${actual}, should be ${expected}"
            ((failed++))
        fi
    done

    # Check loaded kernel modules
    log INFO ""
    log INFO "Modules that are rarely needed"
    local dangerous_modules=("cramfs" "freevxfs" "jffs2" "hfs" "hfsplus" "squashfs" "udf" "dccp" "sctp" "rds" "tipc")
    for mod in "${dangerous_modules[@]}"; do
        if lsmod 2>/dev/null | found "^${mod}[[:space:]]"; then
            log WARNING "  Module '${mod}' is loaded, consider blacklisting"
            ((failed++))
        else
            log SUCCESS "  Module '${mod}' is not loaded"
            ((passed++))
        fi
    done

    # Check module blacklist
    log INFO ""
    log INFO "Blacklist of modules"
    if [[ -d /etc/modprobe.d ]]; then
        local blacklist_count
        blacklist_count=$(grep -rh "^blacklist\|^install.*\/bin\/true\|^install.*\/bin\/false" /etc/modprobe.d/ 2>/dev/null | wc -l)
        log INFO "  Module blacklist entries found: ${blacklist_count}"
        if [[ ${blacklist_count} -ge 5 ]]; then
            log SUCCESS "  Module blacklisting is actively configured"
            ((passed++))
        else
            log WARNING "  Limited module blacklisting, review CIS recommendations"
            ((failed++))
        fi
    fi

    summary "${passed}" "${failed}"
}
