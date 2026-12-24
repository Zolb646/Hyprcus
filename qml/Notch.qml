import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Services.UPower
import Quickshell.Wayland
import Quickshell.Widgets

// A small black island in the middle of one screen edge. It rests as a plain capsule, leans out on
// hover and for short events, and opens into the deck on click. Two quiet ends share its edge.
PanelWindow {
    id: win
    required property var shell
    required property var levels
    required property date now
    readonly property var t: shell.t
    readonly property Look look: Look {theme:win.shell.look.island(win.t)}
    readonly property string edge: shell.edge
    readonly property bool vertical: shell.vertical
    // The edge is the far side of the window: positions count back from there.
    readonly property bool far: edge==="bottom"||edge==="right"
    readonly property var player: shell.player
    readonly property bool playing: !!shell.playing
    readonly property var battery: UPower.displayDevice
    readonly property bool cell: !!battery?.isPresent
    readonly property real charge: battery?.percentage??0
    readonly property bool plugged: [UPowerDeviceState.Charging,UPowerDeviceState.FullyCharged,UPowerDeviceState.PendingCharge].includes(battery?.state)
    readonly property bool warn: cell&&!plugged&&charge<.16
    // A full battery on the charger is not news.
    readonly property bool power: cell&&(warn||battery.state===UPowerDeviceState.Charging)
    readonly property bool open: shell.panel!==""
    readonly property bool level: !open&&!!levels.level
    property bool peek: false
    property bool flash: false
    readonly property string face: open?"deck":level?"level":peek||flash?(player?"song":"glance"):"rest"
    onOpenChanged:{peek=false;flash=false;intent.stop()}
    readonly property color skin: (open?deck.look:look).bg
    // The deck may already point at another page while it fades out, so its last open size is kept.
    property var deckSize: [560,320]
    Binding {target:win;property:"deckSize";value:deck.wanted;when:win.open;restoreMode:Binding.RestoreNone}
    readonly property var sizes: ({
        rest:vertical?[44,playing?92:power?84:108]:[playing?148:power?128:120,32],
        glance:vertical?[184,glance.implicitHeight+44]:[380,84],
        song:vertical?[204,tall.implicitHeight+34]:[430,96],
        level:vertical?[52,236]:[280,44],
        deck:deckSize
    })
    readonly property var size: sizes[face]
    function open_() {deck.open()}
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
    mask:open?whole:parts
    Region {id:whole;item:everything}
    Region {
        id:parts;item:body
        Region {item:win.clear?first:null}
        Region {item:win.clear?last:null}
    }
    Item {id:everything;anchors.fill:parent}
    MouseArea {
        anchors.fill:parent;enabled:win.open;onClicked:win.shell.panel=""
        onWheel:e=>deck.browse(e)
    }
    // On a short edge the island needs the room of the ends, so they step aside, always as a pair.
    readonly property bool clear: 28+(vertical?Math.max(first.height,last.height):Math.max(first.width,last.width))
        <(vertical?height-Math.min(size[1],height-16):width-Math.min(size[0],width-16))/2
    component End: Ends {
        shell:win.shell;look:win.look;now:win.now
        width:implicitWidth;height:implicitHeight
        x:win.vertical?(win.far?win.width-width:0):finish?win.width-width:0
        y:win.vertical?(finish?win.height-height:0):win.far?win.height-height:0
        opacity:win.clear?1:0;visible:opacity>0;enabled:win.clear
        Behavior on opacity {NumberAnimation {duration:win.look.pace*.5;easing.type:Easing.OutCubic}}
    }
    End {id:first}
    End {id:last;finish:true}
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
        width:Math.min(win.sizes[name][0],win.width-16);height:Math.min(win.sizes[name][1],win.height-16)
        // Pinned to the screen edge, centered along it.
        x:win.vertical?(win.far?parent.width-width:0):(parent.width-width)/2
        // An upright page unrolls from its tab row instead of showing its middle first.
        y:win.vertical?(name==="deck"?0:(parent.height-height)/2):win.far?parent.height-height:0
        opacity:shown?1:0
        scale:shown?1:.94
        transformOrigin:({top:Item.Top,bottom:Item.Bottom,left:Item.Left,right:Item.Right})[win.edge]
        visible:opacity>0
        enabled:shown
        layer.enabled:opacity>0&&opacity<1
        layer.effect:MultiEffect {blurEnabled:true;blurMax:28;blur:1-page.opacity}
        Behavior on opacity {
            id:fade
            SequentialAnimation {
                // An open page has to be gone before anything small takes its place.
                PauseAnimation {duration:fade.targetValue?win.look.pace*(page.name!=="deck"&&pages.opacity>0?.4:.16):0}
                NumberAnimation {duration:win.look.pace*(fade.targetValue?.6:page.name==="deck"?.2:.3);easing.type:Easing.OutCubic}
            }
        }
        Behavior on scale {NumberAnimation {duration:win.look.pace*.9;easing.type:Easing.OutCubic}}
    }
    component Cover: ClippingRectangle {
        id:cover
        property real side
        width:side;height:side;radius:Math.min(16,side*.24);color:win.look.raised
        Sign {anchors.centerIn:parent;text:"\ue405";font.pixelSize:cover.side*.5;color:win.look.accent}
        Image {anchors.fill:parent;source:win.player?.trackArtUrl??"";sourceSize.width:384;fillMode:Image.PreserveAspectCrop;asynchronous:true}
    }
    component Battery: Row {
        spacing:2
        Rectangle {
            width:25;height:13;radius:4;color:"transparent";border.width:1;border.color:Qt.alpha(win.look.ink,.45)
            Rectangle {x:2;y:2;height:9;radius:2.5;width:Math.max(3,21*win.charge);color:win.warn||win.plugged?win.look.accent:win.look.ink}
        }
        Rectangle {anchors.verticalCenter:parent.verticalCenter;width:2;height:5;radius:1;color:Qt.alpha(win.look.ink,.45)}
    }
    component Key: Rectangle {
        id:key
        required property string glyph
        property bool main:false
        signal pressed()
        width:main?44:36;height:width;radius:width/2;anchors.verticalCenter:parent?.verticalCenter
        color:main?win.look.accent:over.hovered?win.look.wash:"transparent"
        Sign {anchors.centerIn:parent;text:key.glyph;font.pixelSize:24;color:key.main?win.look.onAccent:win.look.ink}
        HoverHandler {id:over;cursorShape:Qt.PointingHandCursor}
        TapHandler {onTapped:key.pressed()}
    }
    RectangularShadow {
        readonly property real drop:(win.open?14:4)*(win.far?-1:1)
        anchors.fill:body;radius:body.round
        offset:win.vertical?Qt.vector2d(drop,0):Qt.vector2d(0,drop)
        blur:win.open?46:18;spread:win.open?-4:0
        color:Qt.rgba(0,0,0,win.open?.55:.3)
    }
    component Corner: Ear {
        fill:body.color;edge:win.edge
        x:win.vertical?(win.far?win.width-width:0):after?body.x+body.width:body.x-width
        y:win.vertical?(after?body.y+body.height:body.y-height):win.far?win.height-height:0
    }
    Corner {}
    Corner {after:true}
    Rectangle {
        id:body
        x:win.vertical?(win.far?parent.width-width:0):(parent.width-width)/2
        y:win.vertical?(parent.height-height)/2:win.far?parent.height-height:0
        width:Math.min(win.size[0],win.width-16);height:Math.min(win.size[1],win.height-16)
        color:win.skin
        // Only the corners away from the screen edge are round.
        property real round:win.t.radius<4?4:win.open?32:win.face==="rest"?16:win.face==="level"?22:28
        topLeftRadius:win.far?round:0
        topRightRadius:["bottom","left"].includes(win.edge)?round:0
        bottomLeftRadius:["top","right"].includes(win.edge)?round:0
        bottomRightRadius:win.far?0:round
        clip:true
        focus:true
        Keys.onEscapePressed:win.shell.panel=""
        HoverHandler {id:near;onHoveredChanged:intent.restart()}
        Behavior on color {ColorAnimation {duration:win.look.pace}}
        // Big panels settle faster: the same spring on a longer way would swing too far.
        Behavior on width {enabled:win.look.pace>0;SpringAnimation {spring:win.vertical?4:3.6;damping:win.open?(win.vertical?.46:.42):win.vertical?.35:.3;epsilon:.25}}
        Behavior on height {enabled:win.look.pace>0;SpringAnimation {spring:win.vertical?3.6:4;damping:win.open?(win.vertical?.42:.46):win.vertical?.3:.35;epsilon:.25}}
        Behavior on round {NumberAnimation {duration:win.look.pace}}
        // The cover lights the island from behind while a song is shown.
        ClippingRectangle {
            anchors.fill:parent;color:"transparent"
            topLeftRadius:body.topLeftRadius;topRightRadius:body.topRightRadius
            bottomLeftRadius:body.bottomLeftRadius;bottomRightRadius:body.bottomRightRadius
            opacity:(win.face==="song"||win.shell.panel==="media")&&glow.status===Image.Ready?.4:0
            visible:opacity>0
            Behavior on opacity {NumberAnimation {duration:win.look.pace}}
            Image {
                id:glow
                anchors.fill:parent;source:win.player?.trackArtUrl??"";sourceSize.width:96
                fillMode:Image.PreserveAspectCrop;asynchronous:true;visible:false
            }
            MultiEffect {anchors.fill:parent;source:glow;blurEnabled:true;blurMax:64;blur:1;brightness:-.25;autoPaddingEnabled:false}
            // Fades out toward the screen edge, where the island has to stay plain black.
            Rectangle {
                width:win.vertical?Math.min(70,parent.width):parent.width
                height:win.vertical?parent.height:Math.min(70,parent.height)
                x:win.edge==="right"?parent.width-width:0;y:win.edge==="bottom"?parent.height-height:0
                gradient:Gradient {
                    orientation:win.vertical?Gradient.Horizontal:Gradient.Vertical
                    GradientStop {position:0;color:Qt.alpha(body.color,win.far?0:1)}
                    GradientStop {position:1;color:Qt.alpha(body.color,win.far?1:0)}
                }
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
        // Only what is happening now; the clock and the rest live in the ends.
        Face {
            id:rest
            name:"rest"
            Cover {
                side:22;visible:win.playing
                x:win.vertical?(rest.width-width)/2:9;y:win.vertical?12:(rest.height-height)/2
            }
            Loader {
                visible:win.playing
                x:win.vertical?(rest.width-width)/2:rest.width-width-14;y:win.vertical?rest.height-height-14:(rest.height-height)/2
                Component.onCompleted:setSource("Meter.qml",{
                    node:Qt.binding(()=>win.shell.sink),live:Qt.binding(()=>rest.shown&&win.playing),
                    tint:Qt.binding(()=>win.look.accent)
                })
            }
            Grid {
                visible:!win.playing&&win.power
                anchors.centerIn:parent;columns:win.vertical?1:2;spacing:8
                horizontalItemAlignment:Grid.AlignHCenter;verticalItemAlignment:Grid.AlignVCenter
                Battery {}
                Word {text:Math.round(win.charge*100)+(win.vertical?"":"%");font.pixelSize:13;color:win.warn?win.look.accent:win.look.ink}
            }
        }
        Face {
            name:"glance"
            Grid {
                id:glance
                x:win.vertical?22:26;anchors.verticalCenter:parent.verticalCenter
                width:parent.width-2*x;columns:1;rowSpacing:win.vertical?18:0
                Column {
                    Word {text:Qt.formatDateTime(win.now,"HH:mm");font.pixelSize:win.vertical?40:30}
                    Word {text:Qt.formatDateTime(win.now,win.vertical?"dddd":"dddd, d MMMM");font.pixelSize:13;font.weight:500;color:win.look.muted}
                    Word {visible:win.vertical;text:Qt.formatDateTime(win.now,"d MMMM");font.pixelSize:13;font.weight:500;color:win.look.muted}
                }
                Column {
                    visible:win.vertical&&win.cell;spacing:5
                    Charge {}
                    Left {}
                }
            }
            Column {
                visible:!win.vertical&&win.cell;spacing:5
                anchors.right:parent.right;anchors.rightMargin:26;anchors.verticalCenter:parent.verticalCenter
                Charge {anchors.right:parent.right}
                Left {anchors.right:parent.right}
            }
        }
        Face {
            name:"song"
            Player {
                visible:!win.vertical
                shell:win.shell;look:win.look
                anchors.left:parent.left;anchors.right:parent.right;anchors.margins:18
                anchors.verticalCenter:parent.verticalCenter
            }
            Column {
                id:tall
                visible:win.vertical
                x:16;y:16;width:parent.width-32
                Cover {side:parent.width}
                Item {width:1;height:14}
                Word {width:parent.width;horizontalAlignment:Text.AlignHCenter;text:win.shell.title;font.pixelSize:15}
                Item {width:1;height:3}
                Word {
                    width:parent.width;horizontalAlignment:Text.AlignHCenter
                    text:win.player?.trackArtist||win.player?.identity||"";font.pixelSize:13;font.weight:500;color:win.look.muted
                }
                Item {width:1;height:12}
                Row {
                    anchors.horizontalCenter:parent.horizontalCenter;spacing:8
                    Key {glyph:"\ue045";visible:!!win.player?.canGoPrevious;onPressed:win.player?.previous()}
                    Key {glyph:win.player?.isPlaying?"\ue034":"\ue037";main:true;visible:!!win.player?.canPause||!!win.player?.canPlay;onPressed:win.player?.togglePlaying()}
                    Key {glyph:"\ue044";visible:!!win.player?.canGoNext;onPressed:win.player?.next()}
                }
            }
        }
        Face {
            id:gauge
            name:"level"
            readonly property real part:Math.max(0,Math.min(1,win.levels.amount/100))
            Sign {
                text:win.levels.level==="Brightness"?"\ue518":win.shell.speaker(win.levels.amount);font.pixelSize:21
                x:win.vertical?(gauge.width-width)/2:18;y:win.vertical?gauge.height-height-15:(gauge.height-height)/2
            }
            // Upright it fills from the bottom, like a slider on a wall.
            Rectangle {
                x:win.vertical?(gauge.width-width)/2:52;y:win.vertical?44:(gauge.height-height)/2
                width:win.vertical?8:gauge.width-112;height:win.vertical?gauge.height-94:8
                radius:4;color:Qt.alpha(win.look.ink,.18)
                Rectangle {
                    anchors.bottom:parent.bottom
                    width:win.vertical?8:parent.width*gauge.part;height:win.vertical?parent.height*gauge.part:8
                    radius:4;color:win.look.accent
                    Behavior on width {NumberAnimation {duration:win.look.pace*.4;easing.type:Easing.OutCubic}}
                    Behavior on height {NumberAnimation {duration:win.look.pace*.4;easing.type:Easing.OutCubic}}
                }
            }
            Word {
                text:win.levels.amount
                x:win.vertical?(gauge.width-width)/2:gauge.width-width-20;y:win.vertical?15:(gauge.height-height)/2
            }
        }
        Face {
            id:pages
            name:"deck"
            Deck {id:deck;anchors.fill:parent;shell:win.shell;home:win.look;now:win.now;live:win.open}
        }
    }
    component Charge: Row {
        spacing:9
        Word {text:Math.round(win.charge*100)+"%";font.pixelSize:17}
        Battery {anchors.verticalCenter:parent.verticalCenter}
    }
    component Left: Word {
        readonly property real rest:win.battery?.timeToEmpty??0
        font.pixelSize:13;font.weight:500;color:win.look.muted;visible:!!text
        text:win.plugged?(win.charge>.99?"Charged":"Plugged in"):rest>0?Math.floor(rest/3600)+" h "+Math.floor(rest%3600/60)+" min left":""
    }
}
