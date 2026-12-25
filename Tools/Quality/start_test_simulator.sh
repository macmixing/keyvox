#!/usr/bin/env bash
# Starts the newest iOS runtime's iPhone 17 simulator without the system services the KeyVox tests
# never use, and prints its identifier. A new simulator starts every service at once, which needs
# more memory than a CI machine has. `simctl boot --disabledJob` writes its list where iOS 27
# simulators do not read it, so this writes the list the simulator reads.
set -euo pipefail

UNUSED_SERVICES=(
  com.apple.amsengagementd
  com.apple.ap.adprivacyd
  com.apple.assistant_cdmd
  com.apple.assistantd
  com.apple.avatarsd
  com.apple.calaccessd
  com.apple.carkitd
  com.apple.chronod
  com.apple.corespeechd
  com.apple.email.maild
  com.apple.financed
  com.apple.findmy.findmylocated
  com.apple.fitnesscoachingd
  com.apple.GameController.gamecontrollerd
  com.apple.gamed
  com.apple.generativeexperiencesd
  com.apple.geoanalyticsd
  com.apple.healthd
  com.apple.healthrecordsd
  com.apple.homed
  com.apple.intelligenceplatformd
  com.apple.ManagedSettingsAgent
  com.apple.MapKit.SnapshotService
  com.apple.modelcatalogd
  com.apple.modelmanagerd
  com.apple.navd
  com.apple.newsd
  com.apple.parsecd
  com.apple.passd
  com.apple.peopled
  com.apple.photoanalysisd
  com.apple.PosterBoard
  com.apple.rapportd
  com.apple.remindd
  com.apple.routined
  com.apple.SafariBookmarksSyncAgent
  com.apple.ScreenTimeAgent
  com.apple.ScreenTimeSettingsAgent
  com.apple.searchd
  com.apple.sharingd
  com.apple.siri.context.service
  com.apple.siriinferenced
  com.apple.siriknowledged
  com.apple.sirittsd
  com.apple.sociallayerd
  com.apple.suggestd
  com.apple.telephonyutilities.callservicesd
  com.apple.textunderstandingd
  com.apple.triald
  com.apple.UsageTrackingAgent
  com.apple.weatherd
  com.apple.WebBookmarks.webbookmarksd
)

simulator_id="$(xcrun simctl list devices available --json | jq -r '
  [.devices | to_entries[] | select(.key | contains(".iOS-")) | .key as $runtime
    | .value[] | select(.name == "iPhone 17") | {$runtime, udid}]
  | sort_by(.runtime | [scan("[0-9]+") | tonumber]) | last.udid // empty')"
if [[ -z "$simulator_id" ]]; then
  echo "error: no iPhone 17 simulator is available" >&2
  exit 1
fi

state_path="/private/var/tmp/com.apple.CoreSimulator.SimDevice.$simulator_id"
mkdir -p -m 700 "$state_path"
printf '%s\n' "${UNUSED_SERVICES[@]}" \
  | jq -nR '[inputs | {(.): true}] | add' \
  | plutil -convert xml1 -o "$state_path/disabled.plist" -

xcrun simctl bootstatus "$simulator_id" -b >&2
echo "$simulator_id"
