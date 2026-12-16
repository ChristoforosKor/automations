#!/bin/bash
# Library — do NOT put executable logic at top level.

set_site_permissions () {
    if [[ $# -ne 5 ]]; then
        echo "Usage: set_site_permissions <site_dir> <web_dir> <deploy_user> <site_user> <app_user>" >&2
        return 2
    fi

    local site_dir="$1"
    local web_dir="$2"
    local deploy_user="$3"
    local site_user="$4"
    local app_user="$5"

    chown "${deploy_user}:root" "$site_dir" || return 1
    chmod 700 "$site_dir" || return 1

    chown -R "${deploy_user}:${site_user}" "$web_dir" || return 1
    find "$web_dir" -type d -exec chmod 2750 {} + || return 1
    find "$web_dir" -type f -exec chmod 640 {} + || return 1

    if ! command -v setfacl >/dev/null 2>&1; then
        echo "setfacl is required to grant Joomla app-user permissions" >&2
        return 1
    fi

    local relative_path
    for relative_path in images cache administrator/cache logs; do
        if [[ ! -d "${web_dir}/${relative_path}" ]]; then
            echo "Required Joomla directory does not exist: ${web_dir}/${relative_path}" >&2
            return 1
        fi
    done

    setfacl -m "u:${app_user}:rwx" "${web_dir}/images" || return 1

    for relative_path in cache administrator/cache logs; do
        local target="${web_dir}/${relative_path}"
        find "$target" -type d -exec setfacl -m "u:${app_user}:rwx,d:u:${app_user}:rwx" {} + || return 1
        find "$target" -type f -exec setfacl -m "u:${app_user}:rw" {} + || return 1
    done
}
