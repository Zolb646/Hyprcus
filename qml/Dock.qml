import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets

Rectangle {
    id: tray
    required property var pins
    required property bool vertical
    required property color accent
    required property color background
    required property bool animate
    signal launch(string key)
    readonly property var tasks: {
        const seen=new Set()
        return ToplevelManager.toplevels.values.filter(w=>{
            const id=w.appId.toLowerCase()
            if(!id||seen.has(id)||["foot","org.gnome.nautilus","org.quickshell"].includes(id))return false
            seen.add(id)
            return !!DesktopEntries.heuristicLookup(w.appId)?.icon
        }).slice(0,5)
    }
    readonly property var names:({apps:"Applications",terminal:"Terminal",files:"Files",media:"Now playing",settings:"Controls",appearance:"Appearance"})
    implicitWidth:icons.implicitWidth+16
    implicitHeight:icons.implicitHeight+14
    radius:22
    color:Qt.alpha(background,.92)
    border.color:"#24ffffff"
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
                readonly property var app:task?DesktopEntries.heuristicLookup(modelData.appId):null
                width:divider&&!tray.vertical?10:46;height:divider&&tray.vertical?10:46
                Rectangle {
                    visible:tile.divider;anchors.centerIn:parent
                    width:tray.vertical?26:1;height:tray.vertical?1:26;color:"#44ffffff"
                }
                Image {
                    anchors.centerIn:parent
                    sourceSize:Qt.size(80,80)
                    width:38;height:38;fillMode:Image.PreserveAspectFit
                    source:tile.divider?"":tile.task?(tile.app?.icon.startsWith("/")?"file://"+tile.app.icon:Quickshell.iconPath(tile.app?.icon??"","application-x-executable")):"file://"+Quickshell.env("HC_ROOT")+"/assets/dock/"+tile.modelData+".svg"
                    scale:tap.pressed?.92:over.hovered?1.15:1
                    Behavior on scale {NumberAnimation {duration:tray.animate?155:0;easing.type:Easing.OutCubic}}
                }
                Rectangle {
                    visible:tile.task;anchors.horizontalCenter:parent.horizontalCenter
                    y:parent.height+1;width:tile.modelData?.activated?11:4;height:3;radius:2
                    color:tile.modelData?.activated?tray.accent:"#99ffffff"
                }
                HoverHandler {id:over;enabled:!tile.divider;cursorShape:Qt.PointingHandCursor}
                ToolTip.visible:over.hovered
                ToolTip.delay:350
                ToolTip.text:tile.task?(tile.app?.name??"Window"):(tray.names[tile.modelData]??"")
                TapHandler {
                    id:tap;enabled:!tile.divider
                    onTapped:if(tile.task)tile.modelData.activate();else tray.launch(tile.modelData)
                }
            }
        }
    }
}
