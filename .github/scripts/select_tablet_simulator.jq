def version: split(".") | map(tonumber) | [.[0], .[1] // 0, .[2] // 0];

($phone_os | version) as $phone
| [.devices | to_entries[]
   | (.key | capture("^com\\.apple\\.CoreSimulator\\.SimRuntime\\.iOS-(?<v>[0-9-]+)$").v
       | gsub("-"; ".") | version) as $os
   | .value[]
   | select(.isAvailable and (.deviceTypeIdentifier // "" | startswith("com.apple.CoreSimulator.SimDeviceType.iPad-Pro-")))
   | {os: $os, same: ($os == $phone), id: .udid}]
| sort_by(.same, .os, .id) | last | .id
  // error("No available iPad Pro simulator. Install an iOS runtime in Xcode and create an iPad Pro simulator for that runtime.")
