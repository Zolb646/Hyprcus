import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets

Rectangle {
    id: tray
    required property var pins
    required property bool vertical
    required property var look
    required property bool animate
    // Space the window leaves beside the dock for a name.
    readonly property int room: vertical?190:38
    // Which way the names go: away from the screen edge.
    property string side: "bottom"
    signal launch(string key)
    // The application list loads late and is replaced on every rescan, so read it again each time and keep only text.
    function about(id) {
        const known=DesktopEntries.applications.values.length
        const entry=known?DesktopEntries.heuristicLookup(id):null
        return {name:entry?.name??id,icon:entry?.icon??""}
    }
    function picture(icon) {return icon.startsWith("/")?"file://"+icon:icon?Quickshell.iconPath(icon,true):""}
    readonly property var tasks: {
        const seen=new Set()
        return ToplevelManager.toplevels.values.filter(w=>{
            const id=w.appId.toLowerCase()
            if(!id||seen.has(id)||["foot","org.gnome.nautilus","org.quickshell"].includes(id))return false
            seen.add(id)
            return !!tray.about(w.appId).icon
        }).slice(0,5)
    }
    readonly property var names:({apps:"Applications",terminal:"Terminal",files:"Files",media:"Now playing",settings:"Controls",appearance:"Appearance"})
    implicitWidth:icons.implicitWidth+16
    implicitHeight:icons.implicitHeight+14
    radius:look.round
    color:Qt.alpha(look.bg,.92)
    border.color:look.line
    Grid {
        id:icons
        columns:tray.vertical?1:tray.pins.length+tray.tasks.length+1
        anchors.centerIn:parent
        spacing:5
        Repeater {
            model:tray.pins.concat(tray.tasks.length?["divider",...tray.tasks]:[])
            Item {
                id:tile
                required property var modelData
                readonly property bool task:typeof modelData!=="string"
                readonly property bool divider:modelData==="divider"
                readonly property var app:task?tray.about(modelData.appId):null
                width:divider&&!tray.vertical?10:46;height:divider&&tray.vertical?10:46
                Rectangle {
                    visible:tile.divider;anchors.centerIn:parent
                    width:tray.vertical?26:1;height:tray.vertical?1:26;color:tray.look.line
                }
                Image {
                    id:face
                    anchors.centerIn:parent
                    sourceSize:Qt.size(80,80)
                    width:38;height:38;fillMode:Image.PreserveAspectFit
                    source:tile.divider?"":tile.task?tray.picture(tile.app.icon):"file://"+Quickshell.env("HC_ROOT")+"/assets/dock/"+tile.modelData+".svg"
                    scale:tap.pressed?.92:over.hovered?1.15:1
                    Behavior on scale {NumberAnimation {duration:tray.animate?155:0;easing.type:Easing.OutCubic}}
                }
                // Some icon themes and packages have no picture for an app.
                Rectangle {
                    visible:tile.task&&face.status!==Image.Ready&&face.status!==Image.Loading
                    anchors.centerIn:parent;width:38;height:38;radius:10;color:tray.look.raised
                    Text {anchors.centerIn:parent;text:(tile.app?.name??"").charAt(0).toUpperCase();color:tray.look.ink;font.family:tray.look.family;font.pixelSize:18;font.weight:600}
                }
                Rectangle {
                    visible:tile.task;anchors.horizontalCenter:parent.horizontalCenter
                    y:parent.height+1;width:tile.modelData?.activated?11:4;height:3;radius:2
                    color:tile.modelData?.activated?tray.look.accent:tray.look.muted
                }
                HoverHandler {id:over;enabled:!tile.divider;cursorShape:Qt.PointingHandCursor}
                // Drawn in the dock's own window: a popup would take the pointer and hide the dock.
                Rectangle {
                    id:tag
                    x:tray.side==="left"?parent.width+14:tray.side==="right"?-width-14:(parent.width-width)/2
                    y:tray.vertical?(parent.height-height)/2:-height-12
                    width:Math.min(170,word.implicitWidth+20);height:26;radius:8
                    color:tray.look.bg;border.color:tray.look.line
                    opacity:0;visible:opacity>0
                    states:State {name:"on";when:over.hovered&&!!word.text;PropertyChanges {tag.opacity:1}}
                    transitions:Transition {to:"on";SequentialAnimation {PauseAnimation {duration:350}NumberAnimation {property:"opacity";duration:tray.animate?120:0}}}
                    Text {
                        id:word
                        anchors.centerIn:parent;width:Math.min(implicitWidth,150);elide:Text.ElideRight;textFormat:Text.PlainText
                        text:tile.task?tile.app.name:(tray.names[tile.modelData]??"")
                        color:tray.look.ink;font.family:tray.look.family;font.pixelSize:13
                    }
                }
                TapHandler {
                    id:tap;enabled:!tile.divider
                    onTapped:if(tile.task)tile.modelData.activate();else tray.launch(tile.modelData)
                }
            }
        }
    }
}
