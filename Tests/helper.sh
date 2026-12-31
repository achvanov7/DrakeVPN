#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
if [[ -d /Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk ]]; then export SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk; fi
export MACOSX_DEPLOYMENT_TARGET=14.0
swiftc -module-cache-path .build/modules Sources/{Profile,Routing,TunnelProtocol,Engine,HelperClient}.swift .build/HelperBuild.swift Helper/Service.swift Tests/Helper.swift -o .build/helper-tests
codesign -fs - --options runtime .build/helper-tests
.build/helper-tests
