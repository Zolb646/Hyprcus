import QtQuick
import Quickshell.Widgets

// The pages of an upright island. They stay on the screen edge, so the open panel needs no tab row.
Column {
    id: rail
    required property var shell
    required property var look
    required property var deck
    property real room: 240
    readonly property bool hovered: near.hovered
    // The song leans out while the pointer rests on its cover.
    property bool onSong: false
    signal rested(string page)
    readonly property real cell: Math.max(24,Math.min(40,room/Math.max(1,deck.entries.length)))
    width: 46
    HoverHandler {id:near}
    WheelHandler {
        acceptedDevices:PointerDevice.Mouse|PointerDevice.TouchPad
        onWheel:e=>{
            const audio=rail.shell.sink?.audio
            if(rail.shell.panel)rail.deck.browse(e)
            else if(audio)audio.volume=Math.max(0,Math.min(1,audio.volume+e.angleDelta.y/2400))
        }
    }
    Repeater {
        model:rail.deck.entries
        Item {
            id:tab
            required property var modelData
            readonly property string page:modelData[0]
            readonly property bool here:!!rail.shell.panel&&rail.deck.tab===page
            readonly property bool cover:page==="media"&&art.status===Image.Ready
            // A running timer counts down in place of the icon.
            readonly property bool count:page==="today"&&rail.shell.day.timing
            width:rail.width;height:rail.cell
            Accessible.role:Accessible.PageTab
            Accessible.name:modelData[2]
            Rectangle {
                anchors.centerIn:parent;width:Math.min(34,rail.cell-4);height:width
                radius:Math.min(width/2,rail.look.round+3)
                color:tab.here?Qt.alpha(rail.look.ink,.18):over.hovered?rail.look.wash:"transparent"
                Behavior on color {ColorAnimation {duration:rail.look.pace*.4}}
            }
            Text {
                anchors.centerIn:parent;visible:!tab.cover&&!tab.count;text:tab.modelData[1]
                font.family:rail.look.symbols;font.pixelSize:20
                color:tab.here||over.hovered?rail.look.ink:rail.look.muted
            }
            Text {
                anchors.centerIn:parent;visible:tab.count;text:rail.shell.day.clock
                font.family:rail.look.family;font.pixelSize:rail.shell.day.left<3600000?12:10;font.weight:700;font.features:({tnum:1})
                color:rail.shell.day.ticking?rail.look.accent:rail.look.muted
            }
            ClippingRectangle {
                anchors.centerIn:parent;visible:tab.cover;width:24;height:24;radius:7;color:"transparent"
                Image {
                    id:art
                    anchors.fill:parent;source:tab.page==="media"?rail.shell.player?.trackArtUrl??"":""
                    sourceSize.width:96;fillMode:Image.PreserveAspectCrop;asynchronous:true
                }
            }
            HoverHandler {
                id:over
                cursorShape:Qt.PointingHandCursor
                onHoveredChanged:{
                    if(tab.page==="media")rail.onSong=hovered
                    if(hovered)rest.restart();else rest.stop()
                }
            }
            Timer {id:rest;interval:130;onTriggered:rail.rested(tab.page)}
            TapHandler {
                acceptedButtons:Qt.LeftButton
                onTapped:{
                    if(rail.deck.picking&&rail.deck.browsed&&rail.shell.panel)rail.deck.apply()
                    else if(tab.here&&!rail.shell.byHover)rail.shell.panel=""
                    else rail.shell.show(tab.page)
                }
            }
            TapHandler {acceptedButtons:Qt.RightButton;onTapped:rail.shell.show("themes")}
            TapHandler {acceptedButtons:Qt.MiddleButton;onTapped:rail.shell.player?.togglePlaying()}
        }
    }
}
