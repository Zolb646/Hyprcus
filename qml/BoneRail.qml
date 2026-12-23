import QtQuick
import QtQuick.Controls
import Quickshell.Hyprland
import Quickshell.Services.UPower

Item {
    id: rail
    required property var shell
    required property date now
    readonly property var battery: UPower.displayDevice
    readonly property int step: Math.min(42,Math.floor((height-220)/shell.t.workspace_count))
    component Key: Rectangle {
        id: key
        property string glyph
        property string hint
        property bool selected: false
        property bool symbol: true
        signal pressed()
        width: 40; height: 40; radius: 6
        color: hover.hovered ? rail.shell.t.palette[1] : "transparent"
        Text {
            anchors.centerIn: parent
            text: key.glyph
            font.family: key.symbol ? "Material Symbols Rounded" : rail.shell.t.font
            font.pixelSize: key.symbol ? 23 : 15
            font.weight: key.selected ? 700 : 500
            color: key.selected ? rail.shell.accent : rail.shell.fg
        }
        ToolTip.visible: hover.hovered
        ToolTip.delay: 450
        ToolTip.text: hint
        HoverHandler {id:hover;cursorShape:Qt.PointingHandCursor}
        TapHandler {onTapped:key.pressed()}
        Behavior on color {ColorAnimation {duration:110}}
    }
    Column {
        anchors.horizontalCenter:parent.horizontalCenter
        y:12
        spacing:6
        Key {glyph:"\ue5c3";hint:"Applications";onPressed:rail.shell.show("apps")}
        Key {glyph:"\ue40a";hint:"Appearance";onPressed:rail.shell.action("appearance")}
    }
    Column {
        anchors.horizontalCenter:parent.horizontalCenter
        y:Math.min((parent.height-height)/2,parent.height-status.height-height-30)
        Repeater {
            model:rail.shell.t.workspace_count
            Key {
                id: space
                required property int index
                height:rail.step
                glyph:String(index+1).padStart(2,"0")
                symbol:false
                selected:Hyprland.focusedWorkspace?.id===index+1
                hint:"Workspace "+(index+1)
                onPressed:Hyprland.dispatch("workspace "+(index+1))
                opacity:selected?1:.65
                Rectangle {
                    anchors.verticalCenter:parent.verticalCenter
                    x:0;width:3;height:space.selected?18:0
                    radius:1;color:rail.shell.accent
                    Behavior on height {NumberAnimation{duration:150}}
                }
            }
        }
    }
    Column {
        id:status
        anchors.horizontalCenter:parent.horizontalCenter
        anchors.bottom:parent.bottom;anchors.bottomMargin:14
        spacing:4
        Key {visible:!!rail.shell.player;glyph:"\ue405";selected:true;hint:rail.shell.title;onPressed:rail.shell.show("media")}
        Key {
            glyph:rail.shell.sink?.audio?.muted?"\ue04f":"\ue050"
            hint:"Volume  "+Math.round(100*(rail.shell.sink?.audio?.volume??0))+"%"
            onPressed:rail.shell.show("controls")
        }
        Key {
            visible:!!rail.battery?.isPresent
            hint:"Battery  "+Math.round((rail.battery?.percentage??0)*100)+"%"
            onPressed:rail.shell.show("controls")
            Rectangle {
                anchors.centerIn:parent;width:22;height:12;radius:2;color:"transparent";border.color:rail.shell.fg
                Rectangle {x:23;y:4;width:2;height:4;color:rail.shell.fg}
                Rectangle {x:2;y:2;height:8;width:18*(rail.battery?.percentage??0);color:width<4?rail.shell.accent:rail.shell.fg}
            }
        }
        Key {symbol:false;height:50;glyph:Qt.formatDateTime(rail.now,"HH\nmm");hint:Qt.formatDateTime(rail.now,"dddd, d MMMM");onPressed:rail.shell.show("themes")}
    }
}
