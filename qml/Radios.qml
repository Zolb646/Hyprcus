import QtQuick
import QtQuick.Layouts
import Quickshell.Networking
import Quickshell.Bluetooth

// Loaded separately so a Quickshell build without these modules only loses this row.
RowLayout {
    id: radios
    required property var look
    readonly property var wifi: Networking.devices.values.find(d=>d.type===DeviceType.Wifi)??null
    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool present: !!wifi||!!adapter
    spacing: 10
    component Switch: Rectangle {
        id: item
        required property string glyph
        required property string label
        required property bool on
        signal flipped()
        Layout.fillWidth:true;Layout.preferredWidth:1;implicitHeight:56
        radius:Math.min(18,radios.look.round)
        color:on?radios.look.accent:over.hovered?Qt.lighter(radios.look.raised,1.12):radios.look.raised
        readonly property color text:on?radios.look.onAccent:radios.look.ink
        Accessible.role:Accessible.CheckBox
        Accessible.name:label
        RowLayout {
            anchors.fill:parent;anchors.leftMargin:16;anchors.rightMargin:14;spacing:10
            Text {text:item.glyph;font.family:radios.look.symbols;font.pixelSize:22;color:item.text}
            Text {
                Layout.fillWidth:true;text:item.label;color:item.on?radios.look.strong??item.text:item.text;elide:Text.ElideRight;textFormat:Text.PlainText
                font.family:radios.look.family;font.pixelSize:14;font.weight:600
            }
        }
        HoverHandler {id:over;cursorShape:Qt.PointingHandCursor}
        TapHandler {onTapped:item.flipped()}
    }
    Switch {
        visible:!!radios.wifi
        glyph:on?"\ue63e":"\ue648"
        on:Networking.wifiEnabled
        label:radios.wifi?.networks?.values.find(n=>n.connected)?.name??"Wi-Fi"
        onFlipped:Networking.wifiEnabled=!Networking.wifiEnabled
    }
    Switch {
        visible:!!radios.adapter
        glyph:on?"\ue1a7":"\ue1a9"
        on:!!radios.adapter?.enabled
        label:radios.adapter?.devices?.values.find(d=>d.connected)?.name??"Bluetooth"
        onFlipped:radios.adapter.enabled=!radios.adapter.enabled
    }
}
