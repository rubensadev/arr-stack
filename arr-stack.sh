#!/usr/bin/env bash
export COMMUNITY_SCRIPTS_URL="${COMMUNITY_SCRIPTS_URL:-https://raw.githubusercontent.com/rubensadev/arr-stack/master}"
_cs_boot="${COMMUNITY_SCRIPTS_CORE_DIR:-$(dirname "${BASH_SOURCE[0]}")/../../core}/core/build.func"
source "$_cs_boot" 2>/dev/null || source <(curl -fsSL "${COMMUNITY_SCRIPTS_CORE_URL:-https://raw.githubusercontent.com/community-scripts/core/main}/core/build.func")
# Copyright (c) 2021-2026 tteck
# Author: tteck (tteckster)
# License: MIT | https://github.com/community-scripts/ProxmoxVE/raw/main/LICENSE

APP="ArrStack"
var_tags="${var_tags:-arr;media}"
var_cpu="${var_cpu:-4}"
var_ram="${var_ram:-4096}"
var_disk="${var_disk:-14}"
var_os="${var_os:-debian}"
var_version="${var_version:-13}"
var_arm64="${var_arm64:-yes}"
var_unprivileged="${var_unprivileged:-1}"

UPSTREAM_RAW="https://raw.githubusercontent.com/community-scripts/ProxmoxVE/main"
STATE_DIR="/etc/arrstack"
MANIFEST_FILE="${STATE_DIR}/installed_apps.list"
BIN_DIR="/usr/local/bin"

header_info "$APP"
variables
color
catch_errors

function update_script() {
  header_info
  check_container_storage
  check_container_resources

  mkdir -p "$STATE_DIR"
  touch "$MANIFEST_FILE"

  if [[ ! -s "$MANIFEST_FILE" ]]; then
    msg_warn "No apps found in ${MANIFEST_FILE}. Run arrstack-menu inside the container to select apps."
    exit 0
  fi

  msg_info "Updating OS packages"
  $STD apt-get update && $STD apt-get -y upgrade
  msg_ok "Updated OS packages"

  while IFS= read -r app; do
    [[ -z "$app" ]] && continue
    if [[ -x "${BIN_DIR}/update-${app}" ]]; then
      "${BIN_DIR}/update-${app}"
    else
      curl -fsSL "${UPSTREAM_RAW}/install/${app}-install.sh" -o "/tmp/${app}-install.sh"
      bash "/tmp/${app}-install.sh"
    fi
  done <"$MANIFEST_FILE"

  msg_ok "Updated all recorded ArrStack apps successfully!"
  exit
}

start
build_container
description

msg_ok "Completed successfully!\n"
echo -e "${CREATING}${GN}${APP} LXC container has been created!${CL}"
echo -e "${INFO}${YW}Select your apps from the menu inside the container, or re-run anytime with:${CL} ${BGN}arrstack-menu${CL}"