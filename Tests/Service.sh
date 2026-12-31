#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
if [[ -d /Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk ]]; then export SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk; fi
export MACOSX_DEPLOYMENT_TARGET=14.0
[[ $(id -u) != 0 ]]
d=$(mktemp -d /private/tmp/DrakeIPC.XXXXXXXX)
service=local.drakevpn.test.$$
domain=gui/$(id -u)
cleanup() {
    launchctl bootout "$domain/$service" 2>/dev/null || true
    rm -rf "$d"
}
trap cleanup EXIT
sed "s/local.drakevpn.tunnel/$service/g" Sources/TunnelProtocol.swift > "$d/Protocol.swift"
sed -e 's/geteuid() == 0/geteuid() == getuid()/' Helper/Daemon.swift > "$d/Daemon.swift"
cp Helper/Service.swift "$d/Service.swift"
swiftc -module-cache-path .build/modules -O -whole-module-optimization -parse-as-library Sources/{Profile,Routing}.swift "$d"/{Protocol,Service,Daemon}.swift -o "$d/service"
codesign -fs - --options runtime "$d/service"
hash=$(codesign -dvvv "$d/service" 2>&1 | sed -n 's/^CDHash=//p')
cat > "$d/client.swift" <<SRC
import Foundation
@objc(DrakeTunnelProtocol) protocol TunnelProtocol {
    func ping(reply: @escaping (Int) -> Void)
    func connect(_ data: Data, reply: @escaping (Bool) -> Void)
    func disconnect(reply: @escaping () -> Void)
}
let client = NSXPCConnection(machServiceName:"$service",options:[])
client.setCodeSigningRequirement("cdhash H\\"$hash\\"")
client.remoteObjectInterface = NSXPCInterface(with:TunnelProtocol.self)
client.resume()
let sem=DispatchSemaphore(value:0)
let target=client.remoteObjectProxyWithErrorHandler { err in print(err); sem.signal() } as! TunnelProtocol
target.ping { v in print("Handshake",v);sem.signal() }
_ = sem.wait(timeout:.now()+3)
client.invalidate()
SRC
swiftc -module-cache-path .build/modules -O "$d/client.swift" -o "$d/client"
codesign -fs - --options runtime "$d/client"
clienthash=$(codesign -dvvv "$d/client" 2>&1 | sed -n 's/^CDHash=//p')
cat > "$d/test.plist" <<XML
<plist version="1.0"><dict>
<key>Label</key><string>$service</string>
<key>ProgramArguments</key><array>
<string>$d/service</string><string>$(id -u)</string><string>$clienthash</string>
</array>
<key>StandardOutPath</key><string>$d/out</string>
<key>StandardErrorPath</key><string>$d/err</string>
<key>MachServices</key><dict><key>$service</key><true/></dict>
</dict></plist>
XML
launchctl bootstrap "$domain" "$d/test.plist"
for attempt in 1 2 3; do
    "$d/client" | grep 'Handshake 1'
done
echo "PASS: three fresh clients connected to the release service"
