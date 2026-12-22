#!/usr/bin/env bash
# Container images. Sourced by kwt5h13ld.sh
run_container_images() {
    title "Container images"

    if ! check_dependency "docker"; then
        log ERROR "Docker is not installed"
        return 1
    fi
    docker info &>/dev/null || { log ERROR "Docker does not answer. Is it running, and may this user reach it?"; return 1; }

    local passed=0 failed=0

    # List images
    log INFO "Container images on system:"
    docker images --format "table {{.Repository}}\t{{.Tag}}\t{{.Size}}\t{{.CreatedSince}}" 2>/dev/null | while read -r line; do
        echo -e "    ${line}"
    done

    # Check for latest tag
    local latest_count
    latest_count=$(docker images --format '{{.Tag}}' 2>/dev/null | grep -c "^latest$" || true)
    if [[ ${latest_count} -eq 0 ]]; then
        log SUCCESS "No images using 'latest' tag"
        ((passed++))
    else
        log WARNING "Images tagged latest: ${latest_count}. Name a version, so that you know what runs"
        ((failed++))
    fi

    # Dangling images
    local dangling
    dangling=$(docker images -f "dangling=true" -q 2>/dev/null | wc -l)
    if [[ ${dangling} -eq 0 ]]; then
        log SUCCESS "No dangling images"
        ((passed++))
    else
        log WARNING "Images left without a name: ${dangling}. docker image prune removes them"
        ((failed++))
    fi

    # Image vulnerability scanning with Trivy
    if check_dependency "trivy"; then
        log INFO ""
        log INFO "Scanning images with Trivy..."
        docker images --format '{{.Repository}}:{{.Tag}}' 2>/dev/null | grep -v "<none>" | head -10 | while read -r img; do
            log INFO "  Scanning ${img}..."
            trivy image --severity HIGH,CRITICAL --quiet "${img}" 2>/dev/null | tail -5 | while read -r line; do echo -e "    ${line}"; done
        done
    else
        log INFO "Install Trivy for image vulnerability scanning"
    fi

    summary "${passed}" "${failed}"
}
