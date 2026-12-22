#!/usr/bin/env bash
# Docker. Sourced by kwt5h13ld.sh
run_container_docker() {
    title "Docker"

    if ! check_dependency "docker"; then
        log ERROR "Docker is not installed"
        return 1
    fi
    docker info &>/dev/null || { log ERROR "Docker does not answer. Is it running, and may this user reach it?"; return 1; }

    local passed=0 failed=0

    # Docker daemon config
    if [[ -f /etc/docker/daemon.json ]]; then
        log SUCCESS "Docker daemon.json exists"
        ((passed++))
        
        # Check for userns-remap
        if grep -q "userns-remap" /etc/docker/daemon.json 2>/dev/null; then
            log SUCCESS "  User namespace remapping enabled"
            ((passed++))
        else
            log WARNING "  User namespace remapping not configured"
            ((failed++))
        fi

        # Check for live-restore
        if grep -q "live-restore" /etc/docker/daemon.json 2>/dev/null; then
            log SUCCESS "  Live restore enabled"
            ((passed++))
        else
            log WARNING "  Live restore not configured"
            ((failed++))
        fi
    else
        log WARNING "Docker daemon.json not found"
        ((failed++))
    fi

    # Containers running as root
    local root_containers
    # no user at all means root. The name of a container says nothing about its user
    root_containers=$(docker ps -q 2>/dev/null | xargs -I{} docker inspect --format '{{.Name}} {{.Config.User}}' {} 2>/dev/null | awk '$2 == "" || $2 ~ /^(root|0)(:|$)/' | wc -l)
    if [[ ${root_containers} -eq 0 ]]; then
        log SUCCESS "No containers running as root"
        ((passed++))
    else
        log WARNING "Containers running as root: ${root_containers}"
        ((failed++))
    fi

    # Privileged containers
    local priv_containers
    priv_containers=$(docker ps -q 2>/dev/null | xargs -I{} docker inspect --format '{{.Name}} {{.HostConfig.Privileged}}' {} 2>/dev/null | grep -c "true" || true)
    if [[ ${priv_containers} -eq 0 ]]; then
        log SUCCESS "No privileged containers"
        ((passed++))
    else
        log WARNING "Privileged containers: ${priv_containers}"
        ((failed++))
    fi

    # Docker socket permissions
    if [[ -S /var/run/docker.sock ]]; then
        local sock_perms
        sock_perms=$(stat -c "%a" /var/run/docker.sock 2>/dev/null)
        if [[ "${sock_perms}" == "660" || "${sock_perms}" == "600" ]]; then
            log SUCCESS "Docker socket permissions: ${sock_perms}"
            ((passed++))
        else
            log WARNING "Docker socket permissions: ${sock_perms} (should be 660)"
            ((failed++))
        fi
    fi

    # Images with known vulnerabilities
    if check_dependency "trivy"; then
        log INFO "Running Trivy on running container images..."
        while read -r img; do
            local vulns
            vulns=$(trivy image --severity HIGH,CRITICAL --quiet "${img}" 2>/dev/null | grep -c "CRITICAL\|HIGH" || true)
            if [[ ${vulns} -eq 0 ]]; then
                log SUCCESS "  ${img}: No HIGH/CRITICAL vulnerabilities"
                ((passed++))
            else
                log WARNING "  ${img}: ${vulns} HIGH/CRITICAL vulnerabilities"
                ((failed++))
            fi
        done < <(docker ps --format '{{.Image}}' 2>/dev/null | sort -u)
    fi

    summary "${passed}" "${failed}"
}
