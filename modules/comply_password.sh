#!/usr/bin/env bash
# Password policy. Sourced by kwt5h13ld.sh
run_comply_password() {
    title "Password policy"
    local passed=0 failed=0

    # login.defs checks
    local defs="/etc/login.defs"
    if [[ -f "${defs}" ]]; then
        # setting | le or ge | value | what it is
        local params=("PASS_MAX_DAYS|le|365|Longest age of a password, in days" "PASS_MIN_DAYS|ge|1|Shortest age of a password, in days" "PASS_MIN_LEN|ge|8|Shortest length of a password" "PASS_WARN_AGE|ge|7|Days of warning before it expires")
        local check param op wanted desc actual word
        for check in "${params[@]}"; do
            IFS='|' read -r param op wanted desc <<< "${check}"
            actual=$(awk -v p="${param}" '$1 == p {print $2; exit}' "${defs}" 2>/dev/null)
            [[ "${op}" == "le" ]] && word="at most" || word="at least"
            if [[ -z "${actual}" ]]; then
                log WARNING "${desc}: not set"
                ((failed++))
            elif [[ "${op}" == "le" && "${actual}" -le "${wanted}" ]] || [[ "${op}" == "ge" && "${actual}" -ge "${wanted}" ]]; then
                log SUCCESS "${desc}: ${actual}"
                ((passed++))
            else
                log WARNING "${desc}: ${actual}, should be ${word} ${wanted}"
                ((failed++))
            fi
        done
    fi

    # PAM password quality
    if [[ -f /etc/pam.d/common-password ]] || [[ -f /etc/pam.d/system-auth ]]; then
        local pam_file="/etc/pam.d/common-password"
        [[ ! -f "${pam_file}" ]] && pam_file="/etc/pam.d/system-auth"
        if grep -q "pam_pwquality\|pam_cracklib" "${pam_file}" 2>/dev/null; then
            log SUCCESS "  PAM password quality module configured"
            ((passed++))
        else
            log WARNING "  No PAM password quality module"
            ((failed++))
        fi
    fi

    # Account lockout
    if grep -rq "pam_tally2\|pam_faillock" /etc/pam.d/ 2>/dev/null; then
        log SUCCESS "  Account lockout policy configured"
        ((passed++))
    else
        log WARNING "  No account lockout policy found"
        ((failed++))
    fi

    # Empty passwords
    local empty
    empty=$(awk -F: '($2 == "") {print $1}' /etc/shadow 2>/dev/null | wc -l)
    if [[ ${empty} -eq 0 ]]; then
        log SUCCESS "  No accounts with empty passwords"
        ((passed++))
    else
        log WARNING "  ${empty} accounts have empty passwords"
        ((failed++))
    fi

    summary "${passed}" "${failed}"
}
