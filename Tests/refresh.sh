#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ -d /Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk ]]; then export SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk; fi
export MACOSX_DEPLOYMENT_TARGET=14.0
swiftc -module-cache-path .build/modules Sources/{Engine,HelperClient,Model,Profile,Routing,TunnelProtocol,Views,RuleEditor}.swift .build/HelperBuild.swift Tests/Refresh.swift -o .build/refresh-tests
.build/refresh-tests "$@"
