import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.UPower

Rectangle {
    id: strip
    required property var shell
    required property date now
    readonly property var battery: UPower.displayDevice
    readonly property bool narrow: parent.width < 740
    width: content.width + 28
    height: 42
    radius: height / 2
    color: Qt.alpha(shell.bg,shell.t.alpha)
    border.color: Qt.alpha(shell.fg,.12)
    component ButtonArea: Rectangle {
        id: area
        property string hint
        signal activate()
        height: 32
        radius: 16
        color: mouse.hovered ? strip.shell.t.palette[1] : "transparent"
        ToolTip.visible: mouse.hovered
        ToolTip.delay: 550
        ToolTip.text: hint
        HoverHandler {id:mouse;cursorShape:Qt.PointingHandCursor}
        TapHandler { onTapped: area.activate() }
    }
    component LabelText: Text {
        anchors.centerIn:parent
        color:strip.shell.fg
        font.family:strip.shell.t.font
        font.pixelSize:14
        font.weight:600
        textFormat:Text.PlainText
    }
    Row {
        id:content
        anchors.centerIn:parent
        spacing:6
        ButtonArea {
            width:38;hint:"Applications"
            onActivate:strip.shell.show("apps")
            Canvas {
                anchors.centerIn:parent;width:26;height:24
                onPaint:{
                    const c=getContext("2d")
                    c.fillStyle=strip.shell.accent
                    c.beginPath();c.arc(13,11,9,Math.PI,2*Math.PI);c.fill()
                    c.strokeStyle=strip.shell.fg;c.lineWidth=1.6;c.lineCap="round"
                    for(let i=0;i<3;i++){
                        c.beginPath();c.moveTo(2+3*i,14+i*3.4);c.lineTo(24-3*i,14+i*3.4);c.stroke()
                    }
                }
            }
        }
        Row {
            Repeater {
                model:strip.shell.t.workspace_count
                ButtonArea {
                    required property int index
                    readonly property bool active:Hyprland.focusedWorkspace?.id===index+1
                    width:strip.narrow?20:27;hint:"Workspace "+(index+1)
                    onActivate:Hyprland.dispatch("workspace "+(index+1))
                    Rectangle {
                        anchors.centerIn:parent
                        width:parent.active?19:6;height:6;radius:3
                        color:parent.active?strip.shell.accent:Qt.alpha(strip.shell.fg,.48)
                        Behavior on width {NumberAnimation{duration:150}}
                    }
                }
            }
        }
        ButtonArea {
            width:dateLabel.implicitWidth+22
            hint:"Appearance"
            onActivate:strip.shell.action("appearance")
            LabelText {id:dateLabel;text:Qt.formatDateTime(strip.now,strip.narrow?"HH:mm":"ddd, d MMM    HH:mm")}
        }
        ButtonArea {
            visible:!!strip.shell.player
            width:visible?(strip.narrow?36:202):0
            hint:strip.shell.title
            onActivate:strip.shell.show("media")
            LabelText {
                color:strip.shell.accent;width:parent.width-14
                elide:Text.ElideRight;text:strip.narrow?"♫":"♫   "+strip.shell.title
            }
        }
        ButtonArea {
            width:status.implicitWidth+22
            hint:"Volume and brightness"
            onActivate:strip.shell.show("controls")
            Row {
                id:status;anchors.centerIn:parent;spacing:7
                Canvas {
                    width:18;height:18
                    onPaint:{
                        const c=getContext("2d")
                        c.fillStyle=strip.shell.fg;c.strokeStyle=strip.shell.fg;c.lineWidth=1.5
                        c.beginPath();c.moveTo(1,6);c.lineTo(5,6);c.lineTo(9,2);c.lineTo(9,16);c.lineTo(5,12);c.lineTo(1,12);c.fill()
                        for(let r of [5,8]){c.beginPath();c.arc(8,9,r,-.7,.7);c.stroke()}
                    }
                }
                Text {color:strip.shell.fg;font.pixelSize:13;text:strip.shell.sink?.audio?.muted?"Muted":Math.round(100*(strip.shell.sink?.audio?.volume??0))+"%"}
                Rectangle {
                    visible:!!strip.battery?.isPresent
                    anchors.verticalCenter:parent.verticalCenter
                    width:24;height:12;radius:3;color:"transparent";border.color:strip.shell.fg
                    Rectangle {x:2;y:2;height:8;radius:1;width:20*(strip.battery?.percentage??0);color:strip.shell.accent}
                    Rectangle {x:25;y:4;width:2;height:4;color:strip.shell.fg}
                }
                Text {visible:!!strip.battery?.isPresent;color:strip.shell.fg;font.pixelSize:13;text:Math.round(100*(strip.battery?.percentage??0))+"%"}
            }
        }
    }
}
