#!/bin/zsh
set -eu
cd "${0:A:h}/.."
yoran_interface=$(route -n get default | awk '/interface:/{print $2;exit}')
yoran_host=$(ipconfig getifaddr "$yoran_interface")
yoran_endpoint="http://${yoran_host}:3000"
curl --fail --silent --max-time 5 "$yoran_endpoint/health" >/dev/null
exec flutter run --profile --dart-define="API_BASE_URL=$yoran_endpoint/api/v1" "$@"
