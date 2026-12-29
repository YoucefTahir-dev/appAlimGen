# Source in build and start. Keep the toolchain in the deployed source tree.
prepare_render_pg18() {
    local mode="${1:?missing mode}" root target stage package checksum tool
    local enabled="${DRIVE_BACKUP_ENABLED:-false}" oauth="${DRIVE_BACKUP_OAUTH_ENABLED:-false}"
    local true_flag='^[[:space:]]*(true|1)[[:space:]]*$'
    if [[ ! ${enabled,,} =~ $true_flag || ! ${oauth,,} =~ $true_flag ]]; then
        return 0
    fi

    root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)" || return 1
    target="$root/.render-pg18-18.7-pgdg12-2"
    if [[ "$mode" == build ]]; then
        if [[ "$(uname -s):$(uname -m)" != Linux:x86_64 ]] ||
            ! grep -Fxq 'VERSION_CODENAME=bookworm' /etc/os-release; then
            echo 'Drive PG18 provisioning requires Debian 12 amd64' >&2
            return 1
        fi
        if [[ ! -e "$target" ]]; then
            (
                set -e
                umask 022
                stage="$(mktemp -d "$root/.render-pg18-stage.XXXXXXXX")" || exit 1
                trap 'rm -rf -- "$stage"' EXIT
                while read -r checksum package; do
                    curl --fail --silent --show-error --proto '=https' --retry 2 \
                        --connect-timeout 10 --max-time 60 --output "$stage/$package" \
                        "https://apt.postgresql.org/pub/repos/apt/pool/main/p/postgresql-18/$package" || exit 1
                    (cd "$stage" && printf '%s  %s\n' "$checksum" "$package" | sha256sum --strict -c) || exit 1
                    dpkg-deb -x "$stage/$package" "$stage/tree" || exit 1
                done <<'PACKAGES'
4c5cbe1c266f47eca7631e73d8ae3b60582f67120bee3b015110e4b0b4adf76d postgresql-client-18_18.7-1.pgdg12+2_amd64.deb
1da70ff2dbebd26da6b6a225f65b0d2a9a959dd6cfa7b0119af763c5e8b3a9e0 libpq5_18.7-1.pgdg12+2_amd64.deb
PACKAGES
                mkdir "$stage/tree/bin" || exit 1
                for tool in pg_dump pg_restore; do
                    install -m 755 "$root/scripts/render_pg18_wrapper.sh" "$stage/tree/bin/$tool" || exit 1
                    "$stage/tree/bin/$tool" --version || exit 1
                done
                mv -T -- "$stage/tree" "$target"
            ) || return 1
        fi
    elif [[ "$mode" != runtime ]]; then
        return 1
    fi

    if [[ ! -x "$target/bin/pg_dump" || ! -x "$target/bin/pg_restore" ]]; then
        echo 'Drive PG18 artifacts missing; rebuild the service before starting' >&2
        return 1
    fi
    export PATH="$target/bin:$PATH"
}
