#!/usr/bin/env bash
# KWT5H13LD, Kuwait Shield: checks a Linux server, its network and its cloud accounts.
# It reads and reports, and changes no setting.
#
# Ali AlEnezi, https://github.com/SiteQ8/KWT5h13ld, MIT licence

# No "set -e" here: grep and its like return 1 when they find nothing, and an audit goes on to the next check.
set -uo pipefail

VERSION="1.0.0"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MODULES_DIR="${SCRIPT_DIR}/modules"
LOGS_DIR="${SCRIPT_DIR}/logs"
REPORTS_DIR="${SCRIPT_DIR}/reports"
TIMESTAMP="$(date +%Y%m%d_%H%M%S)"
LOG_FILE="${LOGS_DIR}/kwt5h13ld_${TIMESTAMP}.log"
mkdir -p "${LOGS_DIR}" "${REPORTS_DIR}"

OUTPUT_FILE=""
OUTPUT_FORMAT="txt"
TARGET=""
QUIET=0
DEBUG="${DEBUG:-0}"

# group | command | what it looks at
MODULES=(
    "Cloud|cloud-audit|Public buckets, open security groups, public databases, audit trail, disk encryption"
    "Cloud|cloud-iam|Root keys, users without MFA, policies that allow everything, old credentials"
    "Cloud|cloud-network|Flow logs, default security groups, public subnets, plain HTTP listeners"
    "Hardening|harden-linux|Partitions, updates, boot, network settings, file permissions, accounts"
    "Hardening|harden-ssh|13 settings of the SSH server, host keys, ciphers, MACs, authorized_keys"
    "Hardening|harden-kernel|16 kernel settings, 11 modules that are rarely needed, the blacklist"
    "Hardening|harden-services|15 services that are rarely needed, what listens, what runs as root"
    "Network|net-scan|Interfaces, known hosts and open services on a target or the local subnet"
    "Network|net-firewall|ufw, iptables and nftables, default policies, rules that allow everything"
    "Network|net-dns|DNSSEC, zone transfer, SPF, DMARC and CAA of a domain"
    "Network|net-tls|Certificate, key size, protocol versions and weak ciphers of a server"
    "Weaknesses|vuln-system|Security updates, SUID files, files anyone can write, files with no owner"
    "Weaknesses|vuln-web|Six security headers, what the server says about itself, cookie flags"
    "Weaknesses|vuln-deps|Outdated packages, npm audit, pip-audit"
    "Compliance|comply-cis|Signs of eight CIS Controls v8.1 on this machine"
    "Compliance|comply-iso27001|Signs of five ISO/IEC 27001:2022 controls on this machine"
    "Compliance|comply-pci|Signs of six PCI DSS v4.0.1 requirements on this machine"
    "Compliance|comply-password|Password age and length, quality module, lockout, empty passwords"
    "Logs|log-auth|Failed sign-ins and where they come from, root sessions, account changes"
    "Logs|log-syslog|Errors, full disks, processes killed for memory, crashes"
    "Logs|log-audit|Failed calls, sign-ins and access to sensitive files, from auditd"
    "Incident|ir-snapshot|Processes, connections, users, cron and firewall, saved to one file"
    "Incident|ir-processes|Programs deleted while they run, top consumers, hidden processes"
    "Incident|ir-connections|Connections, listeners and traffic to unusual ports"
    "Incident|ir-persistence|Cron, new services, shell profiles, SSH keys, rc.local, LD_PRELOAD"
    "Containers|container-docker|Daemon settings, containers as root or privileged, socket permissions"
    "Containers|container-k8s|Pods as root or privileged, network policies, cluster-admin bindings"
    "Containers|container-images|Images tagged latest, leftovers, Trivy findings"
    "Inventory|asset-inventory|System, hardware, interfaces, packages and services"
    "Inventory|asset-ports|Listening ports, connections and the process behind each"
)

# ---- output ----

paint() {
    RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[0;33m'; CYAN='\033[0;36m'; GRAY='\033[0;90m'; BOLD='\033[1m'; NC='\033[0m'
}
unpaint() { RED=""; GREEN=""; YELLOW=""; CYAN=""; GRAY=""; BOLD=""; NC=""; }
if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then paint; else unpaint; fi

log() {
    local level="$1"; shift
    local msg="$*"
    printf '%s\t%s\t%s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "${level}" "${msg}" >> "${LOG_FILE}"
    msg="${msg#"${msg%%[![:space:]]*}"}"
    case "${level}" in
        INFO)    echo -e "${msg:+        }${msg}" ;;
        SUCCESS) echo -e "  ${GREEN}pass${NC}  ${msg}" ;;
        WARNING) echo -e "  ${YELLOW}look${NC}  ${msg}" ;;
        ERROR)   echo -e "  ${RED}stop${NC}  ${msg}" ;;
        DEBUG)   [[ "${DEBUG}" == "1" ]] && echo -e "${GRAY}        ${msg}${NC}" ;;
    esac
    return 0
}
title() { echo ""; echo -e "${BOLD}$*${NC}"; echo ""; }

# the last line of a module: how many passed and how many need a look
summary() {
    local all=$(( $1 + $2 ))
    echo ""
    if [[ ${all} -eq 0 ]]; then echo "Nothing could be checked."; else echo "$1 of ${all} passed, $(( $1 * 100 / all ))%"; fi
}

# type -P looks for the program itself, past the functions of the same name below
check_dependency() { type -P "$1" &>/dev/null; }

# columns side by side, where the machine has the program for it
table() { if check_dependency column; then column -t; else cat; fi; }

# What nftables or iptables lets through. A ruleset filters what comes in when the chain on the way in has a policy of drop,
# or drops or rejects something, itself or in a chain it jumps to. The chains of Docker and fail2ban are no firewall
nft_filters() {
    awk '
        $1 == "table" { table = $3 }
        $1 == "chain" { chain = table "/" $2; next }
        table ~ /^f2b/ { next }
        /hook input/ { input[chain] = 1 }
        /hook input/ && /policy drop/ { found = 1 }
        /^[^#]*(drop|reject)/ && !/hook/ { drops[chain] = 1 }
        /(jump|goto) / { for (i = 1; i < NF; i++) if ($i == "jump" || $i == "goto") to[chain] = to[chain] " " table "/" $(i + 1) }
        END {
            for (c in input) { if (drops[c]) found = 1; n = split(to[c], t, " "); for (i = 1; i <= n; i++) if (drops[t[i]]) found = 1 }
            exit !found
        }'
}
iptables_filters() {
    awk '
        $1 == "-P" && $2 == "INPUT" && $3 != "ACCEPT" { found = 1 }
        $1 == "-A" && $2 !~ /^f2b-/ { for (i = 3; i < NF; i++) if ($i == "-j" || $i == "-g") { if ($(i + 1) ~ /^(DROP|REJECT)$/) drops[$2] = 1; else to[$2] = to[$2] " " $(i + 1) } }
        END { if (drops["INPUT"]) found = 1; n = split(to["INPUT"], t, " "); for (i = 1; i <= n; i++) if (drops[t[i]]) found = 1; exit !found }'
}

# Is it in what a command prints? `command | grep -q` leaves at the first match, the command then dies of a broken pipe, and
# pipefail turns what was found into what was not. This one reads to the end
found() { [[ "$(grep -c "$@")" -gt 0 ]]; }

# the name of the firewall that filters what comes in, or nothing. ufw that is installed and switched off is none
firewall_on() {
    if [[ "$(LC_ALL=C ufw status 2>/dev/null | head -1)" == "Status: active" ]]; then echo "ufw"
    elif [[ "$(firewall-cmd --state 2>/dev/null)" == "running" ]]; then echo "firewalld"
    elif nft list ruleset 2>/dev/null | nft_filters; then echo "nftables"
    elif iptables -S 2>/dev/null | iptables_filters; then echo "iptables"
    fi
}

# true when the SSH server refuses root. As root the server is asked itself, because a file it includes may say something else
root_ssh_off() {
    local value
    value="$(sshd -T 2>/dev/null | awk '$1 == "permitrootlogin" {print $2; exit}')"
    [[ -n "${value}" ]] || value="$(awk 'tolower($1) == "permitrootlogin" {print tolower($2); exit}' /etc/ssh/sshd_config 2>/dev/null)"
    [[ "${value}" == "no" ]]
}

# A question the cloud account refuses comes back empty, and an empty answer reads as a pass. So the refusals are kept,
# and the module says at its end how many there were
REFUSED="${LOGS_DIR}/.refused"
ask() {
    local errors="${LOGS_DIR}/.errors.${BASHPID}" status
    command "$@" 2>"${errors}"; status=$?
    grep -qiE 'AccessDenied|UnauthorizedOperation|AuthorizationFailed|not authorized|PERMISSION_DENIED|does not have .*(access|permission)|Forbidden' "${errors}" && echo "$1 $2 $3" >> "${REFUSED}"
    rm -f "${errors}"
    return "${status}"
}
aws() { ask aws "$@"; }
az() { ask az "$@"; }
gcloud() { ask gcloud "$@"; }
gsutil() { ask gsutil "$@"; }
refusals() {
    [[ -s "${REFUSED}" ]] || { rm -f "${REFUSED}"; return 1; }
    log WARNING "The account refused $(wc -l < "${REFUSED}" | tr -d ' ') of the questions, so a pass here proves less than it says: $(sort -u "${REFUSED}" | paste -sd, - | sed 's/,/, /g')"
    rm -f "${REFUSED}"
}

# a cloud command that is installed and not signed in answers every question with nothing, which would read as a pass
signed_in() {
    check_dependency "$1" || { log INFO "$1 is not installed, so its checks are skipped"; return 1; }
    local ok=1
    case "$1" in
        aws)    aws sts get-caller-identity &>/dev/null && ok=0 ;;
        az)     az account show &>/dev/null && ok=0 ;;
        gcloud) [[ -n "$(gcloud auth list --filter=status:ACTIVE --format='value(account)' 2>/dev/null)" ]] && ok=0 ;;
    esac
    [[ ${ok} -eq 0 ]] || log WARNING "$1 is installed and not signed in, so its checks are skipped"
    return "${ok}"
}

# ---- report ----

# Every result is already in the log, so the report is made from the lines the module added to it
save_report() {
    local name="$1" from="$2" out="${OUTPUT_FILE:-${REPORTS_DIR}/$1_${TIMESTAMP}.${OUTPUT_FORMAT}}" lines pass look
    lines="$(tail -n "+$(( from + 1 ))" "${LOG_FILE}")"
    pass="$(grep -c $'\tSUCCESS\t' <<< "${lines}")"
    look="$(grep -c $'\tWARNING\t' <<< "${lines}")"
    awk -F'\t' -v format="${OUTPUT_FORMAT}" -v name="${name//_/-}" -v host="$(hostname)" -v day="$(date '+%Y-%m-%d %H:%M')" -v pass="${pass}" -v look="${look}" '
        function json(s) { gsub(/\\/, "\\\\", s); gsub(/"/, "\\\"", s); gsub(/[[:cntrl:]]/, " ", s); return "\"" s "\"" }
        function csv(s)  { gsub(/"/, "\"\"", s); return "\"" s "\"" }
        BEGIN {
            word["SUCCESS"] = "pass"; word["WARNING"] = "look"; word["ERROR"] = "stop"
            if (format == "json") printf "{\n  \"module\": %s,\n  \"host\": %s,\n  \"date\": %s,\n  \"passed\": %d,\n  \"to_look_at\": %d,\n  \"results\": [", json(name), json(host), json(day), pass, look
            else if (format == "csv") print "result,finding"
            else printf "KWT5H13LD %s\n%s, %s\n%d passed, %d to look at\n\n", name, host, day, pass, look
        }
        $2 in word {
            text = $3; sub(/^[ ]+/, "", text)
            if (format == "json") printf "%s\n    { \"result\": \"%s\", \"finding\": %s }", (n++ ? "," : ""), word[$2], json(text)
            else if (format == "csv") print word[$2] "," csv(text)
            else print word[$2] "  " text
        }
        END { if (format == "json") print "\n  ]\n}" }
    ' <<< "${lines}" > "${out}" && echo "Report: ${out}"
}

run_module() {
    local file="${1//-/_}" from
    [[ "${file}" == "report" ]] && file="report_gen"
    [[ -f "${MODULES_DIR}/${file}.sh" ]] || { log ERROR "There is no module called $1"; return 1; }
    # shellcheck source=/dev/null
    source "${MODULES_DIR}/${file}.sh"
    if [[ "${EUID}" -ne 0 && "${file}" =~ ^(harden|comply|log|ir|vuln_system|net_firewall|asset_ports) ]]; then
        echo ""
        echo "This is not root, so files such as /etc/shadow stay closed and a pass on them proves nothing. Run it with sudo."
    fi
    touch "${LOG_FILE}"
    from="$(wc -l < "${LOG_FILE}")"
    "run_${file}"
    local status=$?
    case "${file}" in
        # these write a listing of their own, not a set of checks
        asset_inventory|asset_ports|ir_snapshot|net_scan|report_gen) ;;
        *)  [[ ${status} -eq 0 ]] && save_report "${file}" "${from}" ;;
    esac
    echo ""
    return "${status}"
}

# ---- help and menu ----

show_banner() {
    echo ""
    echo -e "${BOLD}KWT5H13LD ${VERSION}${NC}, Kuwait Shield"
    echo "Checks a Linux server, its network and its cloud accounts. It changes no setting."
}

list_modules() {
    local number="$1" group="" g name what i=0
    for m in "${MODULES[@]}"; do
        IFS='|' read -r g name what <<< "${m}"; i=$(( i + 1 ))
        [[ "${g}" != "${group}" ]] && { group="${g}"; echo ""; echo -e "${BOLD}${group}${NC}"; }
        if [[ "${number}" == "1" ]]; then printf '  %2d  ' "${i}"; else printf '  '; fi
        echo -e "${CYAN}$(printf '%-18s' "${name}")${NC}${what}"
    done
    echo ""
}

show_help() {
    show_banner
    echo ""
    echo "Usage: ./kwt5h13ld.sh [module] [options]"
    echo "With no module it opens a menu."
    list_modules 0
    echo -e "${BOLD}Other commands${NC}"
    echo -e "  ${CYAN}report            ${NC}Puts the text reports of this folder on one HTML page"
    echo -e "  ${CYAN}gui               ${NC}Opens the guide to the modules in a browser"
    echo -e "  ${CYAN}health            ${NC}Lists the programs the modules use and which are missing"
    echo ""
    echo -e "${BOLD}Options${NC}"
    echo "  -t, --target HOST     Server or domain, for net-scan, net-dns, net-tls and vuln-web"
    echo "  -o, --output FILE     Where to write the report, a file in reports/ if left out"
    echo "  -f, --format FORMAT   txt, csv or json"
    echo "  -v, --verbose         Show what is being loaded"
    echo "  -q, --quiet           Leave the heading out"
    echo "      --no-color        Plain text"
    echo "  -h, --help            This text"
    echo ""
    echo "Examples"
    echo "  sudo ./kwt5h13ld.sh harden-linux"
    echo "  ./kwt5h13ld.sh net-tls -t server.example:443"
    echo "  ./kwt5h13ld.sh comply-cis -f json -o cis.json"
    echo ""
    echo "Check only systems you own or have permission to test."
    echo ""
}

show_menu() {
    show_banner
    [[ "${EUID}" -ne 0 ]] && { echo ""; echo "Some checks need root. Run it with sudo to see everything."; }
    while true; do
        list_modules 1
        echo "   r  report, on one page    g  guide    h  programs that are missing    0  leave"
        echo ""
        local choice name
        read -r -p "Choose a number: " choice || break
        case "${choice}" in
            0|q) break ;;
            r)   run_module report ;;
            g)   launch_gui ;;
            h)   run_health_check ;;
            *)
                if [[ "${choice}" =~ ^[0-9]+$ && "${choice}" -ge 1 && "${choice}" -le ${#MODULES[@]} ]]; then
                    IFS='|' read -r _ name _ <<< "${MODULES[choice - 1]}"
                    run_module "${name}"
                else
                    echo "There is no ${choice} in the list."
                fi ;;
        esac
        read -r -p "Press Enter for the list. " _ || break
    done
}

run_health_check() {
    local tool found=0 missing=()
    title "Programs the modules use"
    for tool in awk sed grep ss ip curl openssl dig jq nmap iptables docker kubectl trivy aws az gcloud; do
        if check_dependency "${tool}"; then found=$(( found + 1 )); log SUCCESS "${tool}"; else missing+=("${tool}"); fi
    done
    echo ""
    echo "${found} found${missing[*]:+, missing: ${missing[*]}}"
    echo "A module says so when it needs one that is missing."
    echo ""
}

launch_gui() {
    check_dependency python3 || { log ERROR "The guide needs python3 to be served. You can also open gui/index.html in a browser."; return 1; }
    echo ""
    echo "The guide is at http://localhost:8443, Ctrl+C closes it."
    (sleep 1; { check_dependency xdg-open && xdg-open "http://localhost:8443"; } || { check_dependency open && open "http://localhost:8443"; }) &>/dev/null &
    python3 -m http.server 8443 --bind 127.0.0.1 --directory "${SCRIPT_DIR}/gui"
}

known() {
    local m
    for m in "${MODULES[@]}"; do [[ "${m}" == *"|$1|"* ]] && return 0; done
    return 1
}

main() {
    local module=""
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -o|--output|-f|--format|-t|--target)
                [[ $# -ge 2 ]] || { echo "$1 needs a value. See --help." >&2; exit 2; } ;;&
            -o|--output)  OUTPUT_FILE="$2"; shift 2 ;;
            -f|--format)  OUTPUT_FORMAT="$2"; shift 2 ;;
            -t|--target)  TARGET="$2"; shift 2 ;;
            -v|--verbose) DEBUG=1; shift ;;
            -q|--quiet)   QUIET=1; shift ;;
            -h|--help)    show_help; exit 0 ;;
            --no-color)   unpaint; shift ;;
            report|gui|health) module="$1"; shift ;;
            *) known "$1" || { echo "There is no module or option called $1. See --help." >&2; exit 2; }
               module="$1"; shift ;;
        esac
    done
    [[ "${OUTPUT_FORMAT}" =~ ^(txt|csv|json)$ ]] || { echo "The format is txt, csv or json, not ${OUTPUT_FORMAT}." >&2; exit 2; }

    case "${module}" in
        "")     show_menu ;;
        gui)    launch_gui ;;
        health) run_health_check ;;
        *)      [[ ${QUIET} -eq 1 ]] || show_banner
                run_module "${module}" ;;
    esac
}

main "$@"
