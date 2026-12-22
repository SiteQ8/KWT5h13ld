#!/usr/bin/env bash
# Cloud accounts and permissions. Sourced by kwt5h13ld.sh

run_cloud_iam() {
    
    title "Cloud accounts and permissions"

    local passed=0 failed=0

    # AWS IAM
    if signed_in aws; then
        log INFO "[AWS IAM] Checking for root account usage..."
        local root_keys
        root_keys=$(aws iam get-account-summary --query 'SummaryMap.AccountAccessKeysPresent' --output text 2>/dev/null) || true
        if [[ "${root_keys}" == "0" ]]; then
            log SUCCESS "[AWS] Root account has no access keys"
            ((passed++))
        else
            log WARNING "[AWS] Root account has active access keys, remove them"
            ((failed++))
        fi

        log INFO "[AWS IAM] Checking MFA enforcement on IAM users..."
        local users_without_mfa
        # the command puts all the names on one line, with tabs between them
        users_without_mfa=$(aws iam list-users --query 'Users[].UserName' --output text 2>/dev/null | tr '\t' '\n' | while read -r user; do
            mfa=$(aws iam list-mfa-devices --user-name "${user}" --query 'MFADevices' --output text 2>/dev/null)
            [[ -z "${mfa}" ]] && echo "${user}"
        done | paste -sd, - | sed 's/,/, /g') || true
        if [[ -z "${users_without_mfa}" ]]; then
            log SUCCESS "[AWS] All IAM users have MFA enabled"
            ((passed++))
        else
            log WARNING "[AWS] Users without MFA: ${users_without_mfa}"
            ((failed++))
        fi

        log INFO "[AWS IAM] Checking for overly permissive policies (*)..."
        local star_policies
        star_policies=$(aws iam list-policies --scope Local --query 'Policies[].Arn' --output text 2>/dev/null | tr '\t' '\n' | while read -r arn; do
            ver=$(aws iam get-policy --policy-arn "${arn}" --query 'Policy.DefaultVersionId' --output text 2>/dev/null)
            doc=$(aws iam get-policy-version --policy-arn "${arn}" --version-id "${ver}" --query 'PolicyVersion.Document' --output json 2>/dev/null)
            # an action is written alone or in a list
            jq -e '[.Statement] | flatten | map(select(.Effect == "Allow") | .Action) | flatten | index("*")' <<< "${doc}" &>/dev/null && echo "${arn##*/}"
        done | paste -sd, - | sed 's/,/, /g') || true
        if [[ -z "${star_policies}" ]]; then
            log SUCCESS "[AWS] No local policies with wildcard (*) Action"
            ((passed++))
        else
            log WARNING "[AWS] Policies that allow every action: ${star_policies}"
            ((failed++))
        fi

        log INFO "[AWS IAM] Checking for unused IAM credentials (90+ days)..."
        aws iam generate-credential-report &>/dev/null || true
        sleep 2
        local stale_creds
        # dates written like 2026-06-02T05:14 sort as words, so no awk has to know how to count days
        stale_creds=$(aws iam get-credential-report --output text --query 'Content' 2>/dev/null | base64 -d 2>/dev/null \
            | awk -F, -v limit="$(date -u -d '90 days ago' +%Y-%m-%dT%H:%M 2>/dev/null || date -u -v-90d +%Y-%m-%dT%H:%M)" 'NR > 1 && $5 ~ /^[0-9]/ && $5 < limit {print $1}' | paste -sd, - | sed 's/,/, /g') || true
        if [[ -z "${stale_creds}" ]]; then
            log SUCCESS "[AWS] No credentials unused for 90+ days"
            ((passed++))
        else
            log WARNING "[AWS] Stale credentials (90+ days): ${stale_creds}"
            ((failed++))
        fi

        log INFO "[AWS IAM] Checking password policy strength..."
        local pw_policy
        pw_policy=$(aws iam get-account-password-policy 2>/dev/null) || true
        if [[ -n "${pw_policy}" ]]; then
            local min_len
            min_len=$(echo "${pw_policy}" | jq -r '.PasswordPolicy.MinimumPasswordLength' 2>/dev/null)
            if [[ "${min_len}" -ge 14 ]]; then
                log SUCCESS "[AWS] Password policy minimum length: ${min_len} (meets recommendation)"
                ((passed++))
            else
                log WARNING "[AWS] Password policy minimum length: ${min_len} (recommend 14+)"
                ((failed++))
            fi
        else
            log WARNING "[AWS] No custom password policy set"
            ((failed++))
        fi
    fi

    # Azure IAM
    if signed_in az; then
        log INFO "[Azure] Checking for Global Administrator role assignments..."
        local global_admins
        global_admins=$(az role assignment list --role "Global Administrator" --query '[].principalName' -o tsv 2>/dev/null) || true
        if [[ -n "${global_admins}" ]]; then
            local admin_count
            admin_count=$(echo "${global_admins}" | wc -l)
            if [[ ${admin_count} -le 4 ]]; then
                log SUCCESS "[Azure] Global Admins count (${admin_count}) within recommended limit"
                ((passed++))
            else
                log WARNING "[Azure] ${admin_count} Global Admins, reduce to 2-4"
                ((failed++))
            fi
        fi
    fi

    refusals && ((failed++))
    summary "${passed}" "${failed}"
}
