import QtQuick
import Quickshell.Networking

// The Wi-Fi half of the radios. Loaded on its own, because an older Quickshell lacks its module.
Item {
    id: radio
    readonly property var wifi: Networking.devices.values.find(d=>d.type===DeviceType.Wifi)??null
    readonly property var current: wifi?.networks.values.find(n=>n.connected)??null
    readonly property bool present: !!wifi
    readonly property bool on: Networking.wifiEnabled
    readonly property string name: "Wi-Fi"
    readonly property string label: current?.name??name
    readonly property string glyph: on?"\ue63e":"\ue648"
    readonly property string empty: "Looking for networks"
    // While the list is open the card looks for networks.
    property bool open: false
    // The network last asked for, and why it did not work.
    property var subject: null
    property string trouble: ""
    property bool refused: false
    readonly property var found: open&&on?(wifi?.networks.values??[]).filter(n=>n.name&&(n.signalStrength>0||n.connected||n.stateChanging)):[]
    signal done(var item)
    signal failed(var item)
    function flip(){Networking.wifiEnabled=!Networking.wifiEnabled}
    function before(a,b){return b.connected-a.connected||b.known-a.known||b.signalStrength-a.signalStrength}
    function title(n){return n?.name??""}
    function active(n){return !!n?.connected}
    function sign(n){const s=n?.signalStrength??0;return s<.34?"\ue4ca":s<.67?"\ue4d9":"\ue63e"}
    function free(n){return [WifiSecurityType.Open,WifiSecurityType.Owe].includes(n?.security)}
    function guarded(n){return [WifiSecurityType.Sae,WifiSecurityType.Wpa2Psk,WifiSecurityType.WpaPsk].includes(n?.security)}
    function locked(n){return !!n&&!free(n)}
    function note(n){
        if(!n)return ""
        if(n.connected)return "Connected"
        if(n.stateChanging)return n.state===ConnectionState.Disconnecting?"Disconnecting":"Connecting"
        if(n===subject&&trouble)return trouble
        return n.known?"Saved":""
    }
    // A password field, or a line that says why there is none.
    function asks(n){return !!n&&!n.connected&&!n.stateChanging&&guarded(n)&&(!n.known||(n===subject&&refused))}
    function hint(n){return !n||n.known||free(n)||guarded(n)?"":"This network needs a login. Add it with nmtui or your network settings, then choose it here."}
    // WPA takes no password below eight characters.
    function enough(n,secret){return n?.security===WifiSecurityType.Sae?secret.length>0:secret.length>=8}
    function acts(n){return !n?[]:[...(n.connected||n.stateChanging?["Disconnect"]:asks(n)||hint(n)?[]:["Connect"]),...(n.known?["Forget"]:[])]}
    // True when the row has something to ask or to offer before anything happens.
    function pick(n){
        if(n.connected||n.stateChanging||asks(n)||hint(n))return true
        act(n,"Connect");return false
    }
    function begin(n){subject=n;trouble="";refused=false;late.wait(15000)}
    function act(n,what){
        if(what==="Connect"){begin(n);n.connect()}
        else {subject=null;late.stop();if(what==="Forget")n.forget();else radio.wifi?.disconnect()}
    }
    function enter(n,secret){begin(n);n.connectWithPsk(secret)}
    function lost(text,password){late.stop();trouble=text;refused=password;failed(subject)}
    Connections {
        target:radio.subject
        function onConnectedChanged(){if(radio.subject?.connected){late.stop();radio.trouble="";radio.refused=false;radio.done(radio.subject)}}
        function onConnectionFailed(reason){
            if(reason===ConnectionFailReason.WifiNetworkLost)radio.lost("Out of reach",false)
            else if(radio.guarded(radio.subject))radio.lost("Could not connect. Check the password",true)
            else radio.lost("Could not connect",false)
        }
        function onStateChangingChanged(){if(radio.subject?.stateChanging)late.stop();else if(!radio.subject?.connected)late.wait(700)}
    }
    // NetworkManager can refuse without giving a reason. Once it is connecting, it ends that by itself.
    Timer {
        id:late
        function wait(ms){interval=ms;restart()}
        onTriggered:if(radio.subject&&!radio.subject.connected&&!radio.trouble)radio.lost("Could not connect",false)
    }
    onOpenChanged:if(wifi)wifi.scannerEnabled=open
    Component.onDestruction:if(open&&wifi)wifi.scannerEnabled=false
}
