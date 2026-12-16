#!/bin/bash
# Library — do NOT put executable logic at top level.

set_site_permissions () {
    if [[ $# -ne 5 ]]; then
        echo "Usage: set_site_permissions <site_dir> <web_dir> <data_dir> <deploy_user> <app_user>" >&2
        return 2
    fi

    local site_dir="$1"
    local web_dir="$2"
    local data_dir="$3"
    local deploy_user="$4"
    local app_user="$5"

    chown "${deploy_user}:root" "$site_dir" || return 1
    chmod 700 "$site_dir" || return 1

    chown -R "${deploy_user}:${app_user}" "$web_dir" || return 1
    find "$web_dir" -type d -exec chmod 2750 {} + || return 1
    find "$web_dir" -type f -exec chmod 640 {} + || return 1

    chown -R "${app_user}:${app_user}" "$data_dir" || return 1
    find "$data_dir" -type d -exec chmod 2700 {} + || return 1
    chmod 2750 "${data_dir}/images" || return 1
}
