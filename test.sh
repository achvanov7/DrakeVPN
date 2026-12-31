#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
[[ -x .build/deps/sing-box && -e .build/HelperBuild.swift ]] || ./build.sh
swiftc -module-cache-path .build/modules Sources/{Profile,Routing}.swift Tests/Checks.swift -o .build/checks
if [[ "${1:-}" == --live ]]; then
    swiftc -module-cache-path .build/modules Sources/{Profile,Routing,Engine,TunnelProtocol,HelperClient}.swift .build/HelperBuild.swift Tests/Session.swift -o .build/session
    read -r -s -p "PaperVPN subscription URL: " url || [[ -n "$url" ]]
    echo
    printf '%s' "$url" | .build/checks --live
    printf '%s' "$url" | .build/session
else
    .build/checks
fi
