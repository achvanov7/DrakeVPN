#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
[[ $(uname -m) == arm64 ]] || { echo "Apple silicon required"; exit 1; }
mkdir -p .build/deps
fetch() {
    if [[ ! -f "$1" ]]; then
        curl -fsSL --retry 3 --proto '=https' --proto-redir '=https' "$2" -o "$1.download"
        mv "$1.download" "$1"
    fi
    echo "$3  $1" | shasum -a 256 -c -
}
(
    cd .build/deps
    fetch core.tgz https://github.com/SagerNet/sing-box/releases/download/v1.14.12/sing-box-1.14.12-darwin-arm64.tar.gz 3adef96d98ba1801b4f6af092a43f98d72bfffd773ce5b8a1e1f3b6f055c5e82
    fetch geo.tgz https://codeload.github.com/SagerNet/sing-geoip/tar.gz/c948ee42f8a031c96bda72b172dc97a9906083d5 5ff5fe77b59be8180768230d1d45e420d369dc9df794c2bb0b04ac2e4f325827
    mkdir -p geo
    tar -xzf core.tgz --strip-components 1
    tar -xzf geo.tgz --strip-components 1 -C geo
)
if [[ -d /Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk ]]; then export SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk; fi
export MACOSX_DEPLOYMENT_TARGET=14.0
stage=$(mktemp -d /private/tmp/drakevpn-build.XXXXXXXX)
trap 'rm -rf "$stage"' EXIT
app="$stage/DrakeVPN.app/Contents"
mkdir -p "$app/MacOS" "$app/Resources/geo"
swiftc -module-cache-path .build/modules -O -whole-module-optimization -parse-as-library Sources/{Profile,Routing,TunnelProtocol}.swift Helper/*.swift -o "$app/Resources/TunnelService"
codesign --force --options runtime --sign - --identifier local.drakevpn.tunnel "$app/Resources/TunnelService"
COPYFILE_DISABLE=1 tar -cf "$app/Resources/geo.tar" -C .build/deps geo
service_hash=$(codesign -dv --verbose=4 "$app/Resources/TunnelService" 2>&1 | sed -n 's/^CDHash=//p')
[[ ${#service_hash} == 40 ]]
cat > .build/HelperBuild.swift <<META
enum HelperBuild {
    static let cdhash = "$service_hash"
    static let sha = "$(shasum -a 256 "$app/Resources/TunnelService" | cut -d' ' -f1)"
    static let geo = "$(shasum -a 256 "$app/Resources/geo.tar" | cut -d' ' -f1)"
}
META
swiftc -module-cache-path .build/modules -O -whole-module-optimization -parse-as-library Sources/*.swift .build/HelperBuild.swift -o .build/DrakeVPN
swift -module-cache-path .build/modules Assets/Icon.swift
if [[ ! -f .build/Drake.icns || Assets/Icon.swift -nt .build/Drake.icns ]]; then iconutil -c icns .build/Drake.iconset -o .build/Drake.icns; fi
cp .build/Drake.icns "$app/Resources/"
cp Assets/Info.plist "$app/"
cp .build/DrakeVPN "$app/MacOS/"
cp .build/deps/{sing-box,LICENSE} "$app/Resources/"
cp .build/deps/geo/*.srs "$app/Resources/geo/"
cp Assets/Notices.txt "$app/Resources/"
codesign --force --options runtime --sign - --identifier local.drakevpn.desktop "$stage/DrakeVPN.app"
codesign --verify --strict --deep "$stage/DrakeVPN.app"
target="${1:-DrakeVPN.app}"
ditto "$stage/DrakeVPN.app" "$target"
codesign --verify --deep "$target"
