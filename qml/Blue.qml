import QtQuick
import Quickshell
import Quickshell.Bluetooth

// The Bluetooth half of the radios, with the same functions as Wifi.qml.
Item {
    id: radio
    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool present: !!adapter
    readonly property bool on: !!adapter?.enabled
    readonly property string name: "Bluetooth"
    readonly property string label: adapter?.devices.values.find(d=>d.connected)?.name??name
    readonly property string glyph: on?"\ue1a7":"\ue1a9"
    readonly property string empty: "Looking for devices"
    property bool open: false
    property var subject: null
    property string trouble: ""
    property bool pairs: false
    // A device without a name is only an address, which nobody can recognize.
    readonly property var found: open&&on?(adapter?.devices.values??[]).filter(d=>d.paired||d.connected||d.pairing||d.deviceName):[]
    readonly property bool looking: open&&on
    signal done(var item)
    signal failed(var item)
    function flip(){adapter.enabled=!adapter.enabled}
    function before(a,b){return b.connected-a.connected||b.paired-a.paired||a.name.localeCompare(b.name)}
    function title(d){return d?.name??""}
    function active(d){return !!d?.connected}
    function sign(d){
        const i=d?.icon??""
        return i.startsWith("audio-head")?"\uf01f":i.startsWith("audio")?"\ue32d":i.includes("mouse")?"\ue323"
            :i.includes("keyboard")?"\ue312":i.includes("gaming")?"\ue338":i.includes("phone")?"\ue32c":i.includes("computer")?"\ue30a":"\ue1a7"
    }
    function busy(d){return d?.state===BluetoothDeviceState.Connecting||d?.state===BluetoothDeviceState.Disconnecting}
    function locked(d){return false}
    function note(d){
        if(!d)return ""
        if(d.pairing)return "Pairing"
        if(busy(d))return d.state===BluetoothDeviceState.Disconnecting?"Disconnecting":"Connecting"
        if(d.connected)return d.batteryAvailable?"Connected, battery "+Math.round(d.battery*100)+"%":"Connected"
        if(d===subject&&trouble)return trouble
        return d.paired?"Saved":""
    }
    function asks(d){return false}
    function hint(d){return ""}
    function enough(d,secret){return false}
    function acts(d){return !d?[]:d.pairing?["Cancel"]:[d.connected?"Disconnect":"Connect",...(d.paired?["Forget"]:[])]}
    function pick(d){
        if(d.connected||d.pairing)return true
        if(!busy(d))act(d,"Connect")
        return false
    }
    function act(d,what){
        trouble="";subject=null;pairs=false
        if(what==="Connect"){subject=d;pairs=!d.paired;if(pairs)d.pair();else d.connect()}
        else if(what==="Cancel")d.cancelPair()
        else if(what==="Forget")d.forget()
        else d.disconnect()
    }
    function enter(d,secret){}
    function lost(text){trouble=text;pairs=false;failed(subject)}
    Connections {
        target:radio.subject
        function onPairedChanged(){
            const d=radio.subject
            if(!d?.paired||!radio.pairs)return
            radio.pairs=false
            // Trusted, so it can come back by itself later.
            d.trusted=true
            // The link made for pairing counts as connected already, but carries no sound or keys yet.
            if(d.connected)Quickshell.execDetached(["busctl","call","org.bluez",d.dbusPath,"org.bluez.Device1","Connect"])
            else d.connect()
        }
        function onPairingChanged(){if(!radio.subject?.pairing&&radio.pairs)late.restart()}
        function onStateChanged(){if(radio.subject?.state===BluetoothDeviceState.Disconnected&&!radio.pairs)late.restart()}
        function onConnectedChanged(){if(radio.subject?.connected&&!radio.pairs)radio.done(radio.subject)}
    }
    // The answer and the new state of the device arrive one after the other.
    Timer {
        id:late;interval:700
        onTriggered:{
            const d=radio.subject
            if(!d||radio.trouble||d.connected&&d.paired||d.pairing||radio.busy(d))return
            radio.lost(radio.pairs?"Could not pair. Is it in pairing mode?":"Could not connect. Is it on and near?")
        }
    }
    onLookingChanged:if(adapter&&adapter.discovering!==looking)adapter.discovering=looking
    Component.onDestruction:if(looking&&adapter?.discovering)adapter.discovering=false
}
