import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.UPower
import Quickshell.Wayland
import Quickshell.Widgets

// One surface at the top center that grows into every panel.
PanelWindow {
    id: win
    required property var shell
    required property var levels
    required property date now
    readonly property var look: shell.look
    readonly property var t: shell.t
    readonly property var battery: UPower.displayDevice
    readonly property bool open: shell.panel!==""
    readonly property bool level: !open&&!!levels.level
    readonly property bool picking: ["themes","walls","overview"].includes(shell.panel)
    readonly property string face: !open?(level?"level":"rest"):picking?"pick":["apps","notifications","media"].includes(shell.panel)?shell.panel:"controls"
    // Kept once opened: the application list is slow to build.
    property bool appsUsed:false
    onFaceChanged:if(face==="apps")appsUsed=true
    // Darker than the theme's panes, so the notch reads as part of the screen edge.
    readonly property color skin: {
        const base=(face==="pick"&&pick.item?pick.item.look:look).bg
        return look.luminance(base)<.2?Qt.darker(base,1.55):base
    }
    readonly property var size: ({
        rest:[rest.width+32,34],
        level:[300,46],
        controls:[440,controls.implicitHeight+36],
        media:[460,player.implicitHeight+40],
        apps:[660,430],
        notifications:[440,Math.min(560,height-80,inbox.item?.wanted??116)],
        pick:pick.item?.wanted??[620,284]
    })[face]
    function open_() {
        if(apps.item&&shell.panel==="apps")apps.item.open()
        else if(pick.item&&picking)pick.item.open()
        else body.forceActiveFocus()
    }
    color:"transparent"
    exclusionMode:ExclusionMode.Ignore
    anchors {top:true;bottom:true;left:true;right:true}
    WlrLayershell.namespace:shell.ns+"-notch"
    // The top layer sits below fullscreen windows; panels and levels rise above them.
    WlrLayershell.layer:open||level?WlrLayer.Overlay:WlrLayer.Top
    WlrLayershell.keyboardFocus:open&&!shell.byHover?WlrKeyboardFocus.Exclusive:WlrKeyboardFocus.None
    mask:Region {item:win.open?everything:body}
    Item {id:everything;anchors.fill:parent}
    MouseArea {anchors.fill:parent;enabled:win.open;onClicked:win.shell.panel=""}
    component Word: Text {
        color:win.look.ink;font.family:win.look.family;font.pixelSize:14;font.weight:600
        textFormat:Text.PlainText;elide:Text.ElideRight
    }
    component Face: Item {
        property bool shown:false
        anchors.fill:parent
        opacity:shown?1:0
        visible:opacity>0
        enabled:shown
        Behavior on opacity {NumberAnimation {duration:win.look.pace*.55;easing.type:Easing.OutQuad}}
    }
    RectangularShadow {
        anchors.fill:body;radius:body.bottomLeftRadius
        offset.y:win.open?14:4;blur:win.open?46:16;spread:win.open?-4:0
        color:Qt.rgba(0,0,0,win.open?.55:.35)
    }
    Ear {fill:body.color;anchors.right:body.left}
    Ear {fill:body.color;anchors.left:body.right;flip:true}
    Rectangle {
        id:body
        anchors.horizontalCenter:parent.horizontalCenter
        width:Math.min(win.size[0],win.width-16);height:Math.min(win.size[1],win.height-16)
        color:win.skin
        bottomLeftRadius:win.open?Math.max(8,Math.min(32,win.t.radius*2)):Math.min(16,win.t.radius)
        bottomRightRadius:bottomLeftRadius
        clip:true
        focus:true
        Keys.onEscapePressed:win.shell.panel=""
        Behavior on color {ColorAnimation {duration:win.look.pace}}
        Behavior on width {NumberAnimation {duration:win.look.pace;easing.type:Easing.OutBack;easing.overshoot:.7}}
        Behavior on height {NumberAnimation {duration:win.look.pace;easing.type:Easing.OutBack;easing.overshoot:.55}}
        Behavior on bottomLeftRadius {NumberAnimation {duration:win.look.pace}}
        MouseArea {
            anchors.fill:parent;acceptedButtons:Qt.LeftButton|Qt.RightButton|Qt.MiddleButton
            onClicked:e=>{
                if(win.open)return
                if(e.button===Qt.RightButton)win.shell.show("themes")
                else if(e.button===Qt.MiddleButton)win.shell.player?.togglePlaying()
                else win.shell.show("controls")
            }
            onWheel:e=>{
                const audio=win.shell.sink?.audio
                if(!win.open&&audio)audio.volume=Math.max(0,Math.min(1,audio.volume+(e.angleDelta.y>0?.05:-.05)))
            }
        }
        Face {
            shown:win.face==="rest"
            Item {
                id:rest
                readonly property real side:Math.max(left.implicitWidth,right.implicitWidth)
                anchors.horizontalCenter:parent.horizontalCenter
                width:time.implicitWidth+2*side+36;height:34
                Word {id:time;anchors.centerIn:parent;text:Qt.formatDateTime(win.now,"HH:mm")}
                RowLayout {
                id:left
                height:34;spacing:12
                Row {
                    Repeater {
                        model:win.t.workspace_count
                        Item {
                            required property int index
                            readonly property bool current:Hyprland.focusedWorkspace?.id===index+1
                            readonly property bool numbers:win.t.indicator==="numbers"
                            width:numbers?20:current?30:15;height:34
                            Behavior on width {NumberAnimation {duration:win.look.pace*.6;easing.type:Easing.OutCubic}}
                            Rectangle {
                                visible:!parent.numbers;anchors.centerIn:parent
                                width:parent.width-8;height:win.t.indicator==="lines"?3:7;radius:height/2
                                color:parent.current?win.look.accent:Qt.alpha(win.look.ink,.4)
                            }
                            Word {visible:parent.numbers;anchors.centerIn:parent;text:parent.index+1;color:parent.current?win.look.accent:win.look.muted}
                            HoverHandler {cursorShape:Qt.PointingHandCursor}
                            TapHandler {onTapped:Hyprland.dispatch("workspace "+(parent.index+1))}
                        }
                    }
                }
                ClippingRectangle {
                    visible:!!win.shell.playing
                    Layout.preferredWidth:22;Layout.preferredHeight:22;radius:6;color:win.look.raised
                    Text {anchors.centerIn:parent;text:"\ue405";font.family:win.look.symbols;font.pixelSize:15;color:win.look.accent}
                    Image {anchors.fill:parent;source:win.shell.player?.trackArtUrl??"";sourceSize.width:64;fillMode:Image.PreserveAspectCrop;asynchronous:true}
                    HoverHandler {cursorShape:Qt.PointingHandCursor}
                    TapHandler {onTapped:win.shell.show("media")}
                }
                }
                RowLayout {
                id:right
                anchors.right:parent.right;height:34;spacing:12
                Row {
                    visible:!!win.shell.playing;spacing:3
                    Repeater {
                        model:4
                        Rectangle {
                            required property int index
                            width:3;height:14;radius:2;color:win.look.accent
                            SequentialAnimation on scale {
                                running:!!win.shell.playing&&win.face==="rest"&&win.look.pace>0;loops:Animation.Infinite
                                NumberAnimation {to:.35;duration:230+index*45}
                                NumberAnimation {to:1;duration:290+index*37}
                            }
                        }
                    }
                }
                Row {
                    id:cell
                    readonly property real charge:win.battery?.percentage??0
                    visible:!!win.battery?.isPresent;spacing:2
                    Rectangle {
                        width:25;height:13;radius:4;color:"transparent";border.width:1;border.color:Qt.alpha(win.look.ink,.45)
                        Rectangle {x:2;y:2;height:9;radius:2.5;width:Math.max(3,21*cell.charge);color:cell.charge<.16?win.look.accent:win.look.ink}
                    }
                    Rectangle {anchors.verticalCenter:parent.verticalCenter;width:2;height:5;radius:1;color:Qt.alpha(win.look.ink,.45)}
                }
                }
            }
        }
        Face {
            shown:win.face==="level"
            RowLayout {
                anchors.fill:parent;anchors.leftMargin:18;anchors.rightMargin:18;spacing:13
                Text {text:win.levels.level==="Brightness"?"\ue518":win.levels.amount?"\ue050":"\ue04f";font.family:win.look.symbols;font.pixelSize:21;color:win.look.ink}
                Rectangle {
                    Layout.fillWidth:true;height:8;radius:4;color:win.look.raised
                    Rectangle {width:parent.width*Math.min(1,win.levels.amount/100);height:8;radius:4;color:win.look.second}
                }
                Word {text:win.levels.amount;Layout.preferredWidth:26;horizontalAlignment:Text.AlignRight}
            }
        }
        Face {
            shown:win.face==="controls"
            ColumnLayout {
                id:controls
                x:18;y:16;width:body.width-36;spacing:14
                RowLayout {
                    Layout.leftMargin:4;Layout.rightMargin:4
                    Word {text:Qt.formatDateTime(win.now,"HH:mm");font.pixelSize:30;Layout.fillWidth:true}
                    Word {text:Qt.formatDateTime(win.now,"dddd, d MMMM");color:win.look.muted;font.weight:500}
                }
                Controls {shell:win.shell;Layout.fillWidth:true}
                RowLayout {
                    Layout.leftMargin:4;spacing:22
                    Repeater {
                        model:[["Apps","apps"],["Themes","themes"],["Wallpapers","walls"],["Notifications","notifications"]]
                        Word {
                            required property var modelData
                            text:modelData[0];font.pixelSize:13;color:link.hovered?win.look.accent:win.look.muted
                            HoverHandler {id:link;cursorShape:Qt.PointingHandCursor}
                            TapHandler {onTapped:win.shell.show(modelData[1])}
                        }
                    }
                }
            }
        }
        Face {
            shown:win.face==="media"
            Player {id:player;x:20;y:20;width:body.width-40;shell:win.shell;full:true}
        }
        Face {
            shown:win.face==="apps"
            Loader {
                id:apps
                anchors.fill:parent;active:win.appsUsed
                sourceComponent:Launcher {
                    look:win.look;embedded:true;compact:win.t.launcher==="list"
                    onDismiss:win.shell.panel=""
                }
            }
        }
        Face {
            shown:win.face==="pick"
            Loader {
                id:pick
                anchors.fill:parent;active:win.face==="pick"||parent.visible
                sourceComponent:Switcher {shell:win.shell;embedded:true}
            }
        }
        Face {
            shown:win.face==="notifications"
            Loader {
                id:inbox
                anchors.fill:parent;active:win.face==="notifications"||parent.visible
                sourceComponent:Inbox {shell:win.shell;embedded:true}
            }
        }
    }
}
