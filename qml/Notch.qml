import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Services.UPower
import Quickshell.Wayland
import Quickshell.Widgets

// A small island in the middle of one screen edge. It rests as a plain capsule, leans out on hover
// and for short events, and opens into the deck. Two quiet ends share its edge. On a side edge
// the whole edge is one rail with the pages in its middle, and everything else comes out beside it.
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
    readonly property bool timing: shell.day.timing
    // With nothing else to show the island is the clock, and the end leaves it out.
    readonly property bool idle: !vertical&&!playing&&!power&&!timing
    readonly property bool dated: t.island_clock==="date"
    readonly property bool open: shell.panel!==""
    readonly property bool level: !open&&!!levels.level
    property bool peek: false
    property bool flash: false
    readonly property string face: open?"deck":level?"level":peek||flash?(player?"song":"glance"):"rest"
    onOpenChanged:{peek=false;flash=false;intent.stop()}
    // Themes without blur keep a solid island.
    readonly property string surface: t.blur>0?t.surface??"glass":"black"
    readonly property bool eager: t.island_open==="hover"
    readonly property int base: vertical?46:0
    readonly property color skin: (open?deck.look:look).bg
    // The deck may already point at another page while it fades out, so its last open size is kept.
    property var deckSize: [560,320]
    Binding {target:win;property:"deckSize";value:deck.wanted;when:win.open;restoreMode:Binding.RestoreNone}
    readonly property var sizes: ({
        rest:vertical?[0,160]:[playing?148:power?128:idle&&dated?176:120,32],
        glance:vertical?[184,glance.implicitHeight+44]:[380,84],
        song:vertical?[204,tall.implicitHeight+34]:[430,96],
        level:vertical?[52,236]:[280,44],
        deck:deckSize
    })
    readonly property var size: sizes[face]
    function open_() {deck.open()}
    // With island_announce on, a new song leans out for a moment. The first one after startup does not.
    property string heard
    readonly property string song: playing?shell.title:""
    onSongChanged:{
        if(!song||song===heard)return
        if(heard&&!open&&t.island_announce==="on"){flash=true;flashEnd.restart()}
        heard=song
    }
    Timer {id:flashEnd;interval:3200;onTriggered:win.flash=false}
    // Passing over the island does not open it, and slipping off for a moment does not close it.
    Timer {id:intent;interval:near.hovered||rail.onSong?130:220;onTriggered:{
        win.peek=!win.open&&(win.vertical?win.player&&(rail.onSong||near.hovered&&win.peek):near.hovered)
        if(win.peek&&win.eager&&!win.vertical)win.shell.show(win.playing?"media":"controls",true)
    }}
    // A panel that opened by itself also leaves by itself.
    Timer {interval:350;running:win.open&&win.shell.byHover&&!near.hovered&&!rail.hovered;onTriggered:win.shell.panel=""}
    color:"transparent"
    exclusionMode:ExclusionMode.Ignore
    anchors {top:true;bottom:true;left:true;right:true}
    WlrLayershell.namespace:shell.ns+"-notch"
    // The top layer sits below fullscreen windows; panels and levels rise above them. Hyprland drops
    // a change of the layer that comes before the window's first frame, so that frame is waited for.
    property bool drawn: false
    Connections {
        target:win.drawn?null:everything.Window.window
        function onFrameSwapped() {win.drawn=true}
    }
    WlrLayershell.layer:drawn&&(open||level)?WlrLayer.Overlay:WlrLayer.Top
    WlrLayershell.keyboardFocus:open&&!shell.byHover?WlrKeyboardFocus.Exclusive:WlrKeyboardFocus.None
    mask:open?whole:parts
    Region {id:whole;item:everything}
    Region {
        id:parts;item:body
        Region {item:win.vertical?spine:null}
        Region {item:win.clear&&!first.empty?first:null}
        Region {item:win.clear&&!last.empty?last:null}
    }
    Item {id:everything;anchors.fill:parent}
    MouseArea {
        anchors.fill:parent;enabled:win.open;onClicked:win.shell.panel=""
        onWheel:e=>deck.browse(e)
    }
    // On a short edge the island needs the room of the ends, so they step aside, always as a pair.
    readonly property bool clear: vertical||28+Math.max(first.width,last.width)<(width-Math.min(size[0],width-16))/2
    // One outline for every edge: a runs along the edge, d into the screen.
    function outline(rimOnly) {
        const long=vertical?height:width,b=base,w=Math.max(0,vertical?body.width:body.height)
        const a0=vertical?body.y:body.x,a1=a0+(vertical?body.height:body.width)
        const e=Math.min(14,w/2),r=Math.max(0,Math.min(body.round,w-e,(a1-a0)/2))
        const at=(a,d)=>vertical?(far?width-d:d)+" "+a:a+" "+(far?height-d:d)
        const turned=edge==="bottom"||edge==="left"
        const arc=(n,sweep,a,d)=>"A"+n+" "+n+" 0 0 "+(sweep!==turned?1:0)+" "+at(a,d)
        const line=(a,d)=>"L"+at(a,d)
        if(!rimOnly)return vertical?line(long,0)+line(0,0)+"Z":"Z"
        return (vertical?"M"+at(0,b)+line(a0-e,b):"M"+at(a0-e,b))
            +arc(e,true,a0,b+e)+line(a0,b+w-r)+arc(r,false,a0+r,b+w)+line(a1-r,b+w)+arc(r,false,a1,b+w-r)
            +line(a1,b+e)+arc(e,true,a1+e,b)+(vertical?line(long,b):"")
    }
    RectangularShadow {
        readonly property real drop:(win.open?14:4)*(win.far?-1:1)
        // Under glass it would show through as an uneven stain.
        visible:win.surface==="black"&&body.width>1
        anchors.fill:body;radius:body.round
        offset:win.vertical?Qt.vector2d(drop,0):Qt.vector2d(0,drop)
        blur:win.open?46:18;spread:win.open?-4:0
        color:Qt.rgba(0,0,0,win.open?.55:.3)
    }
    // Hyprland reads layer rules only from its own config, which Hyprcus never edits, so the glass
    // carries its own blur: the wallpaper drawn small, blurred once and stretched over the screen.
    Item {
        id:mist
        anchors.fill:parent;visible:false
        layer.enabled:win.surface!=="black";layer.smooth:true
        layer.textureSize:Qt.size(480,Math.max(1,Math.round(480*height/Math.max(1,width))))
        Image {
            id:pane
            // Reaches past the screen, because the blur fades out at its own border.
            anchors.fill:parent;anchors.margins:-parent.width*.06
            visible:false;asynchronous:true;fillMode:Image.PreserveAspectCrop
            sourceSize.width:540
            source:win.surface!=="black"?"file://"+Quickshell.env("HC_WALL"):""
        }
        MultiEffect {anchors.fill:pane;source:pane;autoPaddingEnabled:false;blurEnabled:true;blur:1;blurMax:64;saturation:.15}
    }
    Glass {
        anchors.fill:parent;frost:mist
        rim:win.outline(true);close:win.outline(false)
        fill:win.skin;ink:win.look.ink;tint:win.look.accent;surface:win.surface
        Behavior on fill {ColorAnimation {duration:win.look.pace}}
    }
    Item {id:spine;width:win.base;height:parent.height;x:win.far?parent.width-width:0;visible:win.vertical}
    Rail {
        id:rail
        visible:win.vertical;shell:win.shell;look:win.look;deck:deck
        x:spine.x;y:Math.max(first.height,(win.height-height)/2)
        room:win.height-2*Math.max(first.height,last.height)-16
        onOnSongChanged:intent.restart()
        onRested:page=>{if(win.eager&&(!win.open||win.shell.byHover))win.shell.show(page,true)}
    }
    component End: Ends {
        shell:win.shell;look:win.look;now:win.now;surface:win.surface;frost:mist;screen:win.screen
        width:implicitWidth;height:implicitHeight
        x:win.vertical?(win.far?win.width-width:0):finish?win.width-width:0
        y:win.vertical?(finish?win.height-height:0):win.far?win.height-height:0
        opacity:win.clear?1:0;visible:opacity>0;enabled:win.clear
        Behavior on opacity {NumberAnimation {duration:win.look.pace*.5;easing.type:Easing.OutCubic}}
    }
    End {id:first}
    End {id:last;finish:true;clock:!win.idle}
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
        y:win.vertical?(parent.height-height)/2:win.far?parent.height-height:0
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
    Rectangle {
        id:body
        x:win.vertical?(win.far?parent.width-width-win.base:win.base):(parent.width-width)/2
        y:win.vertical?(parent.height-height)/2:win.far?parent.height-height:0
        width:Math.max(0,Math.min(win.size[0],win.width-16-win.base));height:Math.min(win.size[1],win.height-16)
        color:"transparent"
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
            // Fades in from the screen edge, so the light has no seam against the rail or the bezel.
            Rectangle {
                id:veil
                anchors.fill:parent;visible:false;layer.enabled:true
                gradient:Gradient {
                    orientation:win.vertical?Gradient.Horizontal:Gradient.Vertical
                    GradientStop {position:win.far?1:0;color:"transparent"}
                    GradientStop {position:win.far?.55:.45;color:"white"}
                }
            }
            MultiEffect {
                anchors.fill:parent;source:glow;autoPaddingEnabled:false
                blurEnabled:true;blurMax:64;blur:1;brightness:-.25
                maskEnabled:true;maskSource:veil;maskThresholdMin:.5;maskSpreadAtMin:1
            }
        }
        MouseArea {
            anchors.fill:parent;acceptedButtons:Qt.LeftButton|Qt.RightButton|Qt.MiddleButton
            cursorShape:win.open?Qt.ArrowCursor:Qt.PointingHandCursor
            onClicked:e=>{
                if(win.open)return
                if(e.button===Qt.RightButton)win.shell.show("themes")
                else if(e.button===Qt.MiddleButton)win.player?.togglePlaying()
                else win.shell.show(win.playing?"media":win.timing?"today":"controls")
            }
            onWheel:e=>{
                const audio=win.shell.sink?.audio
                if(!win.open&&audio)audio.volume=Math.max(0,Math.min(1,audio.volume+(e.angleDelta.y>0?.05:-.05)))
            }
        }
        // What is happening now, or else the time.
        Face {
            id:rest
            name:"rest";visible:!win.vertical&&opacity>0
            Cover {
                side:22;visible:win.playing
                x:win.vertical?(rest.width-width)/2:9;y:win.vertical?12:(rest.height-height)/2
            }
            // A step of the bars repaints the surface they are drawn on, many times a second. On this
            // window that is the whole screen, so they have a small one of their own.
            PopupWindow {
                anchor.window:win
                anchor.rect.x:Math.round((win.width+rest.width)/2)-implicitWidth-14
                anchor.rect.y:(win.far?win.height-rest.height:0)+(rest.height-implicitHeight)/2
                implicitWidth:bars.width;implicitHeight:bars.height
                visible:!!bars.item&&rest.visible&&win.playing&&!win.timing
                // Clicks go through to the island.
                mask:Region {}
                color:"transparent"
                Loader {
                    id:bars
                    opacity:rest.opacity
                    Component.onCompleted:setSource("Meter.qml",{
                        node:Qt.binding(()=>win.shell.sink),live:Qt.binding(()=>rest.shown&&win.playing&&!win.timing),
                        tint:Qt.binding(()=>win.look.accent)
                    })
                }
            }
            Row {
                // Takes the place of the sound bars while music plays.
                visible:win.timing;spacing:6
                anchors.verticalCenter:parent.verticalCenter
                x:win.playing?parent.width-width-14:(parent.width-width)/2
                Sign {anchors.verticalCenter:parent.verticalCenter;text:"\ue425";font.pixelSize:17;color:win.look.accent}
                Word {text:win.shell.day.clock;font.pixelSize:14;font.features:({tnum:1});color:win.shell.day.ticking?win.look.ink:win.look.muted}
            }
            Row {
                visible:win.idle;anchors.centerIn:parent;spacing:10
                Word {visible:win.dated;text:Qt.formatDateTime(win.now,"ddd d MMM");font.weight:500;color:win.look.muted}
                Word {text:Qt.formatDateTime(win.now,"HH:mm");font.features:({tnum:1})}
            }
            Grid {
                visible:!win.playing&&win.power&&!win.timing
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
            Deck {id:deck;anchors.fill:parent;shell:win.shell;home:win.look;now:win.now}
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
