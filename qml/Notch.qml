import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.UPower
import Quickshell.Wayland
import Quickshell.Widgets

// A small black island at the top center. It rests as a clock, leans out on hover
// and for short events, and grows into every panel on click.
PanelWindow {
    id: win
    required property var shell
    required property var levels
    required property date now
    readonly property var t: shell.t
    readonly property Look look: Look {theme:win.shell.look.island(win.t)}
    readonly property var player: shell.player
    readonly property bool playing: !!shell.playing
    readonly property var battery: UPower.displayDevice
    readonly property bool cell: !!battery?.isPresent
    readonly property real charge: battery?.percentage??0
    readonly property bool plugged: [UPowerDeviceState.Charging,UPowerDeviceState.FullyCharged,UPowerDeviceState.PendingCharge].includes(battery?.state)
    readonly property bool warn: cell&&!plugged&&charge<.16
    readonly property bool open: shell.panel!==""
    readonly property bool level: !open&&!!levels.level
    readonly property bool picking: ["themes","walls","overview"].includes(shell.panel)
    property bool peek: false
    property bool flash: false
    readonly property string face: open?(picking?"pick":["apps","notifications","media"].includes(shell.panel)?shell.panel:"controls")
        :level?"level":peek||flash?(player?"song":"glance"):"rest"
    // Kept once opened: the application list is slow to build.
    property bool appsUsed:false
    onFaceChanged:if(face==="apps")appsUsed=true
    onOpenChanged:{peek=false;flash=false;intent.stop()}
    readonly property color skin: (face==="pick"&&pick.item?pick.item.look:look).bg
    readonly property var sizes: ({
        rest:[rest.width,32],
        glance:[380,84],
        song:[430,96],
        level:[280,44],
        controls:[440,controls.implicitHeight+38],
        media:[480,media.implicitHeight+38],
        apps:[660,430],
        notifications:[440,Math.min(560,height-80,inbox.item?.wanted??116)],
        pick:pick.item?.wanted??[620,284]
    })
    readonly property var size: sizes[face]
    function open_() {
        if(apps.item&&shell.panel==="apps")apps.item.open()
        else if(pick.item&&picking)pick.item.open()
        else body.forceActiveFocus()
    }
    // A new song leans out for a moment. The first one after startup does not.
    property string heard
    readonly property string song: playing?shell.title:""
    onSongChanged:{
        if(!song||song===heard)return
        if(heard&&!open){flash=true;flashEnd.restart()}
        heard=song
    }
    Timer {id:flashEnd;interval:3200;onTriggered:win.flash=false}
    // Passing over the island does not open it, and slipping off for a moment does not close it.
    Timer {id:intent;interval:near.hovered?130:220;onTriggered:win.peek=near.hovered&&!win.open}
    color:"transparent"
    exclusionMode:ExclusionMode.Ignore
    anchors {top:true;bottom:true;left:true;right:true}
    WlrLayershell.namespace:shell.ns+"-notch"
    // The top layer sits below fullscreen windows; panels and levels rise above them.
    WlrLayershell.layer:open||level?WlrLayer.Overlay:WlrLayer.Top
    WlrLayershell.keyboardFocus:open&&!shell.byHover?WlrKeyboardFocus.Exclusive:WlrKeyboardFocus.None
    mask:Region {item:win.open?everything:body}
    Item {id:everything;anchors.fill:parent}
    MouseArea {
        anchors.fill:parent;enabled:win.open;onClicked:win.shell.panel=""
        onWheel:e=>{if(win.picking)pick.item?.browse(e)}
    }
    component Word: Text {
        color:win.look.ink;font.family:win.look.family;font.pixelSize:14;font.weight:600
        textFormat:Text.PlainText;elide:Text.ElideRight
    }
    component Sign: Text {color:win.look.ink;font.family:win.look.symbols;font.pixelSize:20}
    // Laid out at its final size, so nothing reflows while the island is still moving.
    component Face: Item {
        id:page
        required property string name
        readonly property bool shown:win.face===name
        anchors.horizontalCenter:parent.horizontalCenter
        width:Math.min(win.sizes[name][0],win.width-16);height:Math.min(win.sizes[name][1],win.height-16)
        opacity:shown?1:0
        scale:shown?1:.94
        transformOrigin:Item.Top
        visible:opacity>0
        enabled:shown
        layer.enabled:opacity>0&&opacity<1
        layer.effect:MultiEffect {blurEnabled:true;blurMax:28;blur:1-page.opacity}
        Behavior on opacity {
            SequentialAnimation {
                PauseAnimation {duration:page.shown?win.look.pace*.16:0}
                NumberAnimation {duration:win.look.pace*(page.shown?.6:.3);easing.type:Easing.OutCubic}
            }
        }
        Behavior on scale {NumberAnimation {duration:win.look.pace*.9;easing.type:Easing.OutCubic}}
    }
    component Cover: ClippingRectangle {
        id:cover
        property real side
        implicitWidth:side;implicitHeight:side;radius:side*.24;color:win.look.raised
        Sign {anchors.centerIn:parent;text:"\ue405";font.pixelSize:cover.side*.5;color:win.look.accent}
        Image {anchors.fill:parent;source:win.player?.trackArtUrl??"";sourceSize.width:256;fillMode:Image.PreserveAspectCrop;asynchronous:true}
    }
    component Bars: Loader {
        property real tall:16
        property int count:5
        property bool wanted:false
        Component.onCompleted:setSource("Meter.qml",{
            node:Qt.binding(()=>win.shell.sink),live:Qt.binding(()=>wanted&&win.playing),
            tint:Qt.binding(()=>win.look.accent),tall:tall,count:count
        })
    }
    component Battery: Row {
        spacing:2
        Rectangle {
            width:25;height:13;radius:4;color:"transparent";border.width:1;border.color:Qt.alpha(win.look.ink,.45)
            Rectangle {x:2;y:2;height:9;radius:2.5;width:Math.max(3,21*win.charge);color:win.warn||win.plugged?win.look.accent:win.look.ink}
        }
        Rectangle {anchors.verticalCenter:parent.verticalCenter;width:2;height:5;radius:1;color:Qt.alpha(win.look.ink,.45)}
    }
    component Nav: RowLayout {
        id:nav
        property string at
        spacing:4
        Repeater {
            model:[["controls","\ue429","Controls"],["media","\ue405","Now playing"],["apps","\ue5c3","Apps"],["themes","\ue40a","Themes"],["walls","\ue3f4","Wallpapers"],["notifications","\ue7f4","Notifications"]]
            Rectangle {
                id:stop
                required property var modelData
                readonly property bool here:nav.at===modelData[0]
                visible:modelData[0]!=="media"||!!win.player
                implicitWidth:40;implicitHeight:32;radius:16
                color:here?win.look.raised:over.hovered?win.look.wash:"transparent"
                Accessible.role:Accessible.Button
                Accessible.name:modelData[2]
                Sign {anchors.centerIn:parent;text:stop.modelData[1];color:stop.here?win.look.accent:over.hovered?win.look.ink:win.look.muted}
                HoverHandler {id:over;cursorShape:Qt.PointingHandCursor}
                TapHandler {onTapped:win.shell.show(stop.modelData[0])}
            }
        }
        Item {Layout.fillWidth:true}
        Word {text:Qt.formatDateTime(win.now,"HH:mm");font.pixelSize:15;Layout.rightMargin:4}
    }
    RectangularShadow {
        anchors.fill:body;radius:body.bottomLeftRadius
        offset.y:win.open?14:4;blur:win.open?46:18;spread:win.open?-4:0
        color:Qt.rgba(0,0,0,win.open?.55:.3)
    }
    Ear {fill:body.color;anchors.right:body.left}
    Ear {fill:body.color;anchors.left:body.right;flip:true}
    Rectangle {
        id:body
        anchors.horizontalCenter:parent.horizontalCenter
        width:Math.min(win.size[0],win.width-16);height:Math.min(win.size[1],win.height-16)
        color:win.skin
        bottomLeftRadius:win.t.radius<4?4:win.open?32:win.face==="rest"?16:win.face==="level"?22:28
        bottomRightRadius:bottomLeftRadius
        clip:true
        focus:true
        Keys.onEscapePressed:win.shell.panel=""
        HoverHandler {id:near;onHoveredChanged:intent.restart()}
        Behavior on color {ColorAnimation {duration:win.look.pace}}
        // Big panels settle faster: the same spring on a longer way would swing too far.
        Behavior on width {enabled:win.look.pace>0;SpringAnimation {spring:3.6;damping:win.open?.42:.3;epsilon:.25}}
        Behavior on height {enabled:win.look.pace>0;SpringAnimation {spring:4;damping:win.open?.46:.35;epsilon:.25}}
        Behavior on bottomLeftRadius {NumberAnimation {duration:win.look.pace}}
        // The cover lights the island from behind while a song is shown.
        ClippingRectangle {
            anchors.fill:parent;color:"transparent"
            bottomLeftRadius:body.bottomLeftRadius;bottomRightRadius:bottomLeftRadius
            opacity:["song","media"].includes(win.face)&&glow.status===Image.Ready?.4:0
            visible:opacity>0
            Behavior on opacity {NumberAnimation {duration:win.look.pace}}
            Image {
                id:glow
                anchors.fill:parent;source:win.player?.trackArtUrl??"";sourceSize.width:96
                fillMode:Image.PreserveAspectCrop;asynchronous:true;visible:false
            }
            MultiEffect {anchors.fill:parent;source:glow;blurEnabled:true;blurMax:64;blur:1;brightness:-.25;autoPaddingEnabled:false}
            // Fades out toward the screen edge, where the corners stay plain.
            Rectangle {
                width:parent.width;height:Math.min(70,parent.height)
                gradient:Gradient {GradientStop {position:0;color:body.color} GradientStop {position:1;color:Qt.alpha(body.color,0)}}
            }
        }
        MouseArea {
            anchors.fill:parent;acceptedButtons:Qt.LeftButton|Qt.RightButton|Qt.MiddleButton
            cursorShape:win.open?Qt.ArrowCursor:Qt.PointingHandCursor
            onClicked:e=>{
                if(win.open)return
                if(e.button===Qt.RightButton)win.shell.show("themes")
                else if(e.button===Qt.MiddleButton)win.player?.togglePlaying()
                else win.shell.show(win.playing?"media":"controls")
            }
            onWheel:e=>{
                const audio=win.shell.sink?.audio
                if(!win.open&&audio)audio.volume=Math.max(0,Math.min(1,audio.volume+(e.angleDelta.y>0?.05:-.05)))
            }
        }
        Face {
            name:"rest"
            Item {
                id:rest
                // Only what is happening now sits next to the clock.
                readonly property real side:win.playing?46:win.warn||win.plugged?52:0
                width:Math.max(124,time.implicitWidth+2*side+28);height:32
                Word {id:time;anchors.centerIn:parent;text:Qt.formatDateTime(win.now,"HH:mm")}
                Cover {side:22;visible:win.playing;x:8;anchors.verticalCenter:parent.verticalCenter}
                Bars {
                    visible:win.playing;wanted:win.face==="rest"
                    anchors.right:parent.right;anchors.rightMargin:13;anchors.verticalCenter:parent.verticalCenter
                }
                Battery {
                    visible:!win.playing&&win.cell&&(win.warn||win.plugged)
                    anchors.right:parent.right;anchors.rightMargin:12;anchors.verticalCenter:parent.verticalCenter
                }
            }
        }
        Face {
            name:"glance"
            Column {
                x:26;anchors.verticalCenter:parent.verticalCenter
                Word {text:Qt.formatDateTime(win.now,"HH:mm");font.pixelSize:30}
                Word {text:Qt.formatDateTime(win.now,"dddd, d MMMM");font.pixelSize:13;font.weight:500;color:win.look.muted}
            }
            Column {
                visible:win.cell;spacing:5
                anchors.right:parent.right;anchors.rightMargin:26;anchors.verticalCenter:parent.verticalCenter
                Row {
                    anchors.right:parent.right;spacing:9
                    Word {text:Math.round(win.charge*100)+"%";font.pixelSize:17}
                    Battery {anchors.verticalCenter:parent.verticalCenter}
                }
                Word {
                    readonly property real rest:win.battery?.timeToEmpty??0
                    anchors.right:parent.right;font.pixelSize:13;font.weight:500;color:win.look.muted;visible:!!text
                    text:win.plugged?(win.charge>.99?"Charged":"Plugged in"):rest>0?Math.floor(rest/3600)+" h "+Math.floor(rest%3600/60)+" min left":""
                }
            }
        }
        Face {
            name:"song"
            Player {
                shell:win.shell;look:win.look
                anchors.left:parent.left;anchors.right:parent.right;anchors.margins:18
                anchors.verticalCenter:parent.verticalCenter
            }
        }
        Face {
            name:"level"
            RowLayout {
                anchors.fill:parent;anchors.leftMargin:18;anchors.rightMargin:20;spacing:13
                Sign {text:win.levels.level==="Brightness"?"\ue518":win.levels.amount?"\ue050":"\ue04f";font.pixelSize:21}
                Rectangle {
                    Layout.fillWidth:true;height:8;radius:4;color:win.look.raised
                    Rectangle {
                        width:parent.width*Math.min(1,win.levels.amount/100);height:8;radius:4;color:win.look.accent
                        Behavior on width {NumberAnimation {duration:win.look.pace*.4;easing.type:Easing.OutCubic}}
                    }
                }
                Word {text:win.levels.amount;Layout.preferredWidth:26;horizontalAlignment:Text.AlignRight}
            }
        }
        Face {
            name:"controls"
            ColumnLayout {
                id:controls
                x:18;y:16;width:parent.width-36;spacing:16
                Nav {at:"controls";Layout.fillWidth:true}
                Controls {shell:win.shell;look:win.look;Layout.fillWidth:true}
            }
        }
        Face {
            name:"media"
            ColumnLayout {
                id:media
                x:18;y:16;width:parent.width-36;spacing:18
                Nav {at:"media";Layout.fillWidth:true}
                Player {shell:win.shell;look:win.look;full:true;Layout.fillWidth:true;Layout.leftMargin:4;Layout.rightMargin:4}
                Bars {tall:34;count:59;wanted:win.face==="media";Layout.alignment:Qt.AlignHCenter}
            }
        }
        Face {
            name:"apps"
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
            name:"pick"
            Loader {
                id:pick
                anchors.fill:parent;active:win.face==="pick"||parent.visible
                sourceComponent:Switcher {shell:win.shell;home:win.look;embedded:true}
            }
        }
        Face {
            name:"notifications"
            Loader {
                id:inbox
                anchors.fill:parent;active:win.face==="notifications"||parent.visible
                sourceComponent:Inbox {shell:win.shell;look:win.look;embedded:true}
            }
        }
    }
}
