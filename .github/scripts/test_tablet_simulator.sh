#!/usr/bin/env bash
set -euo pipefail
selector="$(dirname "$0")/select_tablet_simulator.jq"
inventory='{"devices":{
  "com.apple.CoreSimulator.SimRuntime.iOS-18-5":[
    {"isAvailable":true,"deviceTypeIdentifier":"com.apple.CoreSimulator.SimDeviceType.iPad-Pro-11-inch","udid":"same"},
    {"isAvailable":false,"deviceTypeIdentifier":"com.apple.CoreSimulator.SimDeviceType.iPad-Pro-13-inch","udid":"unavailable"}],
  "com.apple.CoreSimulator.SimRuntime.iOS-26-1":[
    {"isAvailable":true,"deviceTypeIdentifier":"com.apple.CoreSimulator.SimDeviceType.iPad-Pro-13-inch","udid":"latest"},
    {"isAvailable":true,"deviceTypeIdentifier":"com.apple.CoreSimulator.SimDeviceType.iPhone-17","udid":"phone"}],
  "com.apple.CoreSimulator.SimRuntime.tvOS-30-0":[
    {"isAvailable":true,"deviceTypeIdentifier":"com.apple.CoreSimulator.SimDeviceType.Apple-TV","udid":"tv"}]}}'
[[ "$(jq -er --arg phone_os 18.5.0 -f "$selector" <<<"$inventory")" == same ]]
[[ "$(jq -er --arg phone_os 17.0 -f "$selector" <<<"$inventory")" == latest ]]
if jq -er --arg phone_os 18.5 -f "$selector" <<< '{"devices":{}}' >/dev/null 2>&1; then
    echo 'Expected an inventory without an available iPad Pro to fail' >&2
    exit 1
fi
