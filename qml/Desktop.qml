import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import QtQuick.Controls
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Mpris
import Quickshell.Services.UPower
import Quickshell.Io
import Quickshell.Services.Pipewire

ShellRoot {
    id: root
    readonly property var t: JSON.parse(Quickshell.env("HC_THEME"))
    readonly property string ns: Quickshell.env("HC_NS")
    readonly property bool notch: t.shell==="notch"
    readonly property Look look: Look {theme:root.t}
    readonly property color bg: t.palette[0]
    readonly property color fg: t.palette[2]
    readonly property color accent: t.palette[3]
    readonly property string edge: t.edge??"top"
    readonly property bool vertical: ["left","right"].includes(edge)
    readonly property string style: t.pattern
    property var lastPlayed:null
    readonly property var playing:Mpris.players.values.find(p=>p.isPlaying&&valid(p))??null
    function valid(p){return !!p?.trackTitle?.trim() && p.trackTitle.trim().toLowerCase()!=="nothing playing"}
    onPlayingChanged:if(playing)lastPlayed=playing
    readonly property var player:playing??(lastPlayed&&Mpris.players.values.includes(lastPlayed)&&valid(lastPlayed)&&lastPlayed.playbackState===MprisPlaybackState.Paused?lastPlayed:null)
    readonly property bool picking:["overview","walls","themes"].includes(panel)
    Island {id:dynamicIsland;shell:root}
    readonly property Day day: Day {}
    readonly property Lyrics lyrics: Lyrics {shell:root}
    readonly property bool canScrub: !!player?.canSeek && !!player?.lengthSupported && player.length>0
    readonly property bool islandMode: ["glass","monochrome","cyberpunk"].includes(style)
    readonly property bool square: ["void","retro","cyberpunk","productivity"].includes(style)
    readonly property string feature: ({ossuary:"",stillwater:"",plain:"",zen:"Focus",nordic:"Calendar",productivity:"Windows",retro:"Start",cyberpunk:"System",monochrome:"Desktops",glass:"Launch",void:""})[style]
    readonly property string page:feature.toLowerCase()
    readonly property var windows:ToplevelManager.toplevels.values
    property int remaining:1500
    property bool counting:false
    property double deadline:0
    function toggleFocus(){
        if(!counting){
            if(!remaining)remaining=1500
            deadline=Date.now()+remaining*1000
        }
        counting=!counting
    }
    Timer {running:root.counting;interval:1000;repeat:true;onTriggered:{
        root.remaining=Math.max(0,Math.ceil((root.deadline-Date.now())/1000))
        if(!root.remaining)root.counting=false
    }}
    onPlayerChanged:if(!player && panel==="media")panel=""
    function modules(parts){
        return parts.filter(k=>!["media","island"].includes(k))
    }
    readonly property var sink: Pipewire.defaultAudioSink
    // The same speaker everywhere on the island; muted counts as 0.
    function speaker(amount) {return !amount?"\ue04f":amount<50?"\ue04d":"\ue050"}
    property string panel: ""
    // The bar or island lives on one monitor: the one chosen with `hytheme monitor`, or a remaining output
    // while that one is unplugged. The wallpaper and the dock are on all of them.
    property string wanted: ""
    Outputs {id:outputs;screens:Quickshell.screens;preferred:root.wanted}
    readonly property var main: outputs.primary
    // The window is built anew on the other monitor, so an open page needs the keyboard again.
    onMainChanged:if(panel)focusPanel()
    FileView {
        path:(Quickshell.env("HYTHEME_HOME")||Quickshell.env("HOME")+"/.local/share/hytheme")+"/monitor"
        watchChanges:true;printErrors:false
        onFileChanged:reload()
        onLoaded:root.wanted=text().trim()
        onLoadFailed:root.wanted=""
    }
    function room(screen) {return Hyprland.monitorFor(screen)?.activeWorkspace?.id??Hyprland.focusedWorkspace?.id??1}
    // A Hyprland whose config is Lua takes its orders in Lua too. Every order goes through here.
    readonly property bool lua: Quickshell.env("HC_LUA")==="1"
    function visit(space) {Hyprland.dispatch(lua?`hl.dsp.focus({ workspace = ${space} })`:`workspace ${space}`)}
    // Hyprland drops the look of the theme when it reads its config again.
    Connections {
        target:Hyprland
        function onRawEvent(event) {if(event.name==="configreloaded")root.run([root.bin,"look"])}
    }
    // Quickshell does not come back by itself from every crash.
    Component.onCompleted:run([bin,"keep",Quickshell.shellDir])
    function run(args) { Quickshell.execDetached(args) }
    // Lives here, not in the picker: closing the picker must not kill a half-done switch.
    readonly property bool applying: applyJob.running
    property string applyError: ""
    function apply(args) {
        if(applyJob.running)return
        applyError=""
        applyJob.command=args
        applyJob.running=true
    }
    Process {
        id:applyJob
        stderr:StdioCollector {onStreamFinished:if(text)root.applyError=text}
    }
    readonly property color tint: look.accent
    function focusPanel(){Qt.callLater(()=>{
        (notch?notches:panels).instances[0]?.open_()
    })}
    onPanelChanged:if(panel)readLight.running=true
    readonly property bool bottom: edge==="bottom"
    readonly property string title: player?.trackTitle || ""
    readonly property string bin: Quickshell.env("HC_BIN")
    property bool byHover:false
    function show(page, hover=false){
        if(page==="launch"||page==="apps"){
            byHover=false
            panel="apps"
            focusPanel()
            return
        }
        if(page==="media"&&!player)return
        byHover=hover
        panel=page
        focusPanel()
    }
    IpcHandler {
        target:"island"
        function apps():void {if(root.panel==="apps")root.panel="";else root.show("apps")}
        function feature():void {root.show(root.page||"controls")}
        function themes():void {root.show("themes")}
        function notifications():void {root.show("notifications")}
        function overview():void {root.show("overview")}
        function walls():void {root.show("walls")}
        function today():void {root.show("today")}
        function media():void {root.show("media")}
        function close():void {root.panel=""}
        function state():string {return root.panel}
    }
    function action(k) {
        if(k==="feature"){show(page);return}
        if(k==="themes"){show(k);return}
        if(k==="island"||k==="media"){show("media");return}
        panel=""
        switch(k) {
        case "apps": show("apps"); break
        case "files": run(["xdg-open",Quickshell.env("HOME")]); break
        case "terminal": run([Quickshell.env("HC_BIN"),"launch","terminal"]); break
        case "next": run([Quickshell.env("HC_BIN"),"next"]); break
        case "appearance": show("overview"); break
        case "alerts": run(["swaync-client","-t"]); break
        default: show("controls")
        }
    }
    readonly property bool needsStats: style==="cyberpunk"|| t.desktop==="stats" || t.modules.some(g=>g.includes("monitor"))
    property string ram: "RAM"
    FileView {
        id: memory
        path:root.needsStats?"/proc/meminfo":""
        onLoaded:{
            const src=text()
            const total=src.match(/MemTotal: +([0-9]+)/)
            const free=src.match(/MemAvailable: +([0-9]+)/)
            if(total&&free)root.ram=Math.round(100*(1-Number(free[1])/Number(total[1])))+"%"
        }
    }
    Timer {interval:5000;running:root.needsStats;repeat:true;onTriggered:memory.reload()}
    SystemClock { id: clock; precision: SystemClock.Minutes }
    PwObjectTracker { objects: root.sink ? [root.sink] : [] }
    component Chip: Rectangle {
        id: chip
        property string label
        property bool selected: false
        signal clicked()
        implicitWidth: Math.max(30,txt.implicitWidth+18)
        implicitHeight: 30
        radius: root.square?3:Math.min(root.t.radius,15)
        color: selected ? root.accent : hover.hovered ? root.t.palette[1] : "transparent"
        Behavior on color { ColorAnimation { duration: root.t.speed*27 } }
        Text { id: txt; anchors.centerIn: parent; text:chip.label; color:chip.selected?root.bg:root.fg; font.family:root.look.family; font.pixelSize:13; font.weight:500; textFormat:Text.PlainText }
        HoverHandler { id:hover; cursorShape:Qt.PointingHandCursor }
        TapHandler { onTapped: chip.clicked() }
    }
    component Group: Rectangle {
        id: group
        required property var parts
        property var screen: null
        property bool upright:root.vertical
        implicitWidth: grid.implicitWidth+14
        implicitHeight:grid.implicitHeight+8
        radius:root.square?2:Math.max(12,root.t.radius)
        color:root.style==="retro"?root.t.palette[1]:Qt.alpha(root.bg,root.t.alpha)
        border.color:root.style==="cyberpunk"?root.accent:root.style==="retro"?root.fg:Qt.alpha(root.fg,.14)
        Grid {
            id:grid; anchors.centerIn:parent; columns:group.upright?1:Math.max(1,group.parts.length);spacing:3
            Repeater {
                model:group.parts
                delegate: Loader {
                    id: partLoader
                    required property string modelData
                    sourceComponent: modelData==="workspaces"?spaces:normal
                    Component {
                        id:spaces
                        Grid {
                            columns:group.upright?1:root.t.workspace_count
                            Repeater {
                                model:root.t.workspace_count
                                Chip {
                                    required property int index
                                    readonly property bool current:root.room(group.screen)===index+1
                                    readonly property bool numbers:root.t.indicator==="numbers"
                                    selected:numbers&&current
                                    implicitWidth:numbers?30:group.upright?32:24
                                    label:numbers?String(index+1):""
                                    Rectangle {
                                        visible:!parent.numbers
                                        anchors.centerIn:parent
                                        width:parent.current?18:root.t.indicator==="lines"?11:6
                                        height:root.t.indicator==="lines"?4:6
                                        radius:height/2
                                        color:parent.current?root.accent:Qt.alpha(root.fg,.42)
                                        Behavior on width {NumberAnimation{duration:root.t.speed?140:0}}
                                    }
                                    onClicked: root.visit(index+1)
                                }
                            }
                        }
                    }
                    Component {
                        id:normal
                        Chip {
                            label: {
                                const key=partLoader.modelData
                                const icons={themes:"◈",apps:"⠿",settings:"⚙",terminal:">_",files:"▤",appearance:"◈",alerts:"◇",light:"☀",media:"♫",sound:"◖",battery:"BAT",monitor:"SYS"}
                                if(key==="feature"){
                                    if(root.style==="zen")return root.counting||root.remaining!==1500?root.stamp(root.remaining):"◎   Focus"
                                    if(root.style==="nordic")return Qt.formatDateTime(clock.date,"ddd\ndd")
                                    if(root.style==="productivity")return "▤ "+root.windows.length
                                    if(root.style==="retro")return "▦  Start"
                                    if(root.style==="cyberpunk")return "SYS // "+root.ram
                                    return root.feature
                                }
                                if(key==="themes") return group.upright||(group.screen?.width??1920)<1300?"◈":"◈   Themes"
                                if(key==="monitor") return root.ram
                                if(key==="battery") return UPower.displayDevice?.isPresent?Math.round(100*UPower.displayDevice.percentage)+"%":"AC"
                                if(key==="clock") return Qt.formatDateTime(clock.date,group.upright?"HH\nmm":"HH:mm")
                                if(key==="title") return group.upright?"◈":(Hyprland.activeToplevel?.title??"Desktop").slice(0,22)
                                if(key==="island") return group.upright?"♫":"♫   "+(root.player?.trackTitle || "Media").slice(0,32)
                                if(key==="sound"&&root.sink?.audio) return (group.upright?"":"◖  ")+Math.round(root.sink.audio.volume*100)+"%"
                                return icons[key]??key
                            }
                            onClicked:root.action(partLoader.modelData)
                            ToolTip.visible:hint.hovered
                            ToolTip.delay:450
                            ToolTip.text:partLoader.modelData==="feature"?root.feature:partLoader.modelData==="themes"?"Switch theme":partLoader.modelData
                            HoverHandler {id:hint}

                        }
                    }
                }
            }
        }
    }
    Variants {
        model:outputs.ready
        PanelWindow {
            required property var modelData
            screen:modelData
            id:wallpaper
            WlrLayershell.namespace:root.ns+"-wall"
            WlrLayershell.layer:WlrLayer.Background
            exclusionMode:ExclusionMode.Ignore
            anchors {left:true;right:true;top:true;bottom:true}
            Backdrop {anchors.fill:parent;animate:root.t.speed>0}
            // Placed by the widget itself, so nothing may size it: a Loader would stretch it over the screen.
            Widget {shell:root;now:clock.date;output:wallpaper.modelData?.name??"";here:!!root.main&&wallpaper.modelData===root.main}
        }
    }
    Variants {
        model:root.main?[root.main]:[]
        PanelWindow {
            required property var modelData
            screen:modelData
            id:bar
            mask:root.notch?nothing:null
            Region {id:nothing}
            readonly property bool lake:root.style==="stillwater"&&!root.vertical&&!root.notch
            readonly property bool bone:root.style==="ossuary"&&root.vertical&&!root.notch
            Loader {anchors.fill:parent;active:bar.bone;sourceComponent:Component {BoneRail {shell:root;now:clock.date;screen:bar.modelData}}}
            LakeBar {
                readonly property bool displaced:root.t.island==="top"&&dynamicIsland.visible
                visible:bar.lake&&(!displaced||parent.width>1240)
                anchors.verticalCenter:parent.verticalCenter
                x:displaced?0:(parent.width-width)/2
                shell:root;now:clock.date;screen:bar.modelData
                scale:Math.min(1,parent.width/width)
                Behavior on x {NumberAnimation {duration:root.t.speed?250:0;easing.type:Easing.OutCubic}}
            }
            Rectangle {
                anchors.fill:parent
                visible:!root.notch&&(root.style==="retro"||root.style==="productivity")
                color:root.style==="retro"?root.t.palette[1]:root.bg
                border.width:1;border.color:Qt.alpha(root.fg,.18)
            }
            Row {
                visible:!root.notch&&root.style==="retro"&&!root.vertical
                anchors.centerIn:parent
                spacing:4
                Repeater {
                    model:parent.visible?root.windows.slice(0,3):[]
                    Chip {
                        required property var modelData
                        label:(modelData?.appId||modelData?.title||"Window").slice(0,12)
                        selected:!!modelData?.activated
                        onClicked:modelData?.activate()
                    }
                }
            }
            WlrLayershell.namespace:root.ns+"-bar"
            color:"transparent"
            anchors {left:root.edge!=="right";right:root.edge!=="left";top:root.edge!=="bottom";bottom:root.edge!=="top"}
            // Notch themes only reserve a strip here; the island and its ends are drawn in their own window.
            readonly property int gap:root.notch?0:root.t.margin
            margins {top:bar.gap;bottom:bar.gap;left:bar.gap;right:bar.gap}
            implicitWidth:root.vertical?root.notch?46:Math.max(bar.bone?44:72,root.t.height):1
            implicitHeight:root.vertical?1:root.notch?34:Math.max(40,root.t.height)
            Repeater {
                model:root.notch||bar.lake||bar.bone?[]:root.t.modules
                Group {
                    required property var modelData
                    required property int index
                    screen:bar.modelData
                    visible:parts.length>0
                    parts: {
                        const parts=root.modules(modelData)
                        const hasClock=root.t.modules.some(g=>g.includes("clock"))
                        const hasMedia=root.t.modules.some(g=>g.includes("media")||g.includes("island"))
                        if(index===0){
                            const keys=["themes",...parts]
                            if(root.style==="retro")return ["feature",...keys.filter(k=>k!=="apps")]
                            if(root.style==="zen")return ["themes",...parts,...root.t.modules[1].filter(k=>k==="workspaces")]

                            if(root.style==="monochrome")return ["themes","feature",...parts.filter(k=>k!=="title")]
                            if(root.style==="glass")return ["themes","feature",...parts.filter(k=>k!=="apps")]
                            return keys
                        }
                        if(index===1){
                            if(root.vertical)return [...(root.feature?["feature"]:[]),...parts]
                            if(root.islandMode&&root.player)return []
                            if(root.style==="cyberpunk")return ["feature"]
                            if(root.style==="zen")return ["feature"]
                            if(root.style==="retro"||root.style==="void")return []
                            return parts
                        }
                        let keys=parts
                        if(!hasClock||root.t.modules[1].includes("clock"))keys=["clock",...keys]
                        if(root.style==="cyberpunk")keys=keys.filter(k=>k!=="monitor").concat(root.player?["feature"]:[])

                        return keys
                    }
                    scale:root.vertical?Math.min(1,parent.height*.32/height,parent.width/width):Math.min(1,parent.width*.32/width)
                    transformOrigin:index===1?Item.Center:root.vertical?(index===0?Item.Top:Item.Bottom):(index===0?Item.Left:Item.Right)
                    x:(parent.width-width)*(root.vertical?.5:index/2)
                    y:(parent.height-height)*(root.vertical?index/2:.5)
                }
            }
        }
    }
    Variants {
        model:root.t.dock!=="off"&&root.modules(root.t.pins).length>0?outputs.ready:[]
        PanelWindow {
            required property var modelData
            screen:modelData
            WlrLayershell.namespace:root.ns+"-dock"
            color:"transparent"
            anchors {bottom:root.t.dock==="bottom";left:root.t.dock==="left";right:root.t.dock==="right"}
            id:shelf
            readonly property string side: root.t.dock
            readonly property bool hides: root.t.dock_mode==="hide"
            readonly property bool out: !hides||near.hovered||linger.running||dock.busy||dock.held
            // Zero still keeps clear of a bar on the same edge, but moves no windows.
            exclusiveZone:root.t.dock_mode==="reserve"?(side==="bottom"?deep:wide):0
            // The dock and its gap to the edge. The rest of the window shows names, a menu and growing icons, and lets clicks through.
            readonly property int wide: dock.width+(side==="bottom"?0:10)
            readonly property int deep: dock.height+(side==="bottom"?10:0)
            readonly property int left: side==="bottom"?dock.spare:side==="right"?dock.room:0
            readonly property int top: side==="bottom"?dock.room:dock.spare
            implicitWidth:wide+(side==="bottom"?2*dock.spare:dock.room);implicitHeight:deep+(side==="bottom"?top:2*dock.spare)
            // While hidden only a thin strip at the edge takes the pointer. An open menu takes the whole window.
            readonly property rect live: {
                const r=dock.reach
                if(dock.busy)return Qt.rect(0,0,width,height)
                if(!out)return side==="bottom"?Qt.rect(left,height-4,wide,4):Qt.rect(side==="right"?width-4:0,top,4,deep)
                if(side==="bottom")return Qt.rect(left+r.x,top+r.y,r.width,height-top-r.y)
                return side==="left"?Qt.rect(0,top+r.y,dock.rest+r.width,r.height):Qt.rect(left+r.x,top+r.y,width-left-r.x,r.height)
            }
            mask:Region {x:shelf.live.x;y:shelf.live.y;width:shelf.live.width;height:shelf.live.height}
            Timer {id:linger;interval:350}
            Item {
                anchors.fill:parent
                // The dock has to be inside: icons take the hover from anything that is not their parent.
                HoverHandler {id:near;onHoveredChanged:if(!hovered)linger.restart()}
                Dock {
                    id:dock
                    side:shelf.side
                    readonly property int rest: shelf.side==="left"?10:shelf.left
                    x:shelf.out||shelf.side==="bottom"?rest:shelf.side==="left"?-width:shelf.width
                    y:shelf.out||shelf.side!=="bottom"?shelf.top:shelf.height
                    Behavior on x {enabled:shelf.hides&&root.t.speed>0;NumberAnimation {duration:200;easing.type:Easing.OutCubic}}
                    Behavior on y {enabled:shelf.hides&&root.t.speed>0;NumberAnimation {duration:200;easing.type:Easing.OutCubic}}
                    pins:root.modules(root.t.pins)
                    vertical:root.t.dock!=="bottom"
                    look:root.look
                    size:root.t.dock_size;zoom:root.t.dock_zoom/100
                    dots:root.t.dock_dots==="on";bounce:root.t.dock_bounce==="on"
                    hot:near.hovered
                    over:shelf.side==="bottom"?near.point.position.y-y>=-grow:shelf.side==="left"?near.point.position.x-x<=width+grow:near.point.position.x-x>=-grow
                    at:shelf.side==="bottom"?near.point.position.x-x:near.point.position.y-y
                    animate:root.t.speed>0
                    onLaunch:key=>root.action(key)
                }
            }
        }
    }
    component Caption: Text {
        color:root.look.ink;font.family:root.look.family;font.pixelSize:14;elide:Text.ElideRight;textFormat:Text.PlainText
    }
    component Pill: Rectangle {
        id:pill
        property string title
        property bool active:false
        signal pressed()
        implicitWidth:word.implicitWidth+30;implicitHeight:35;radius:root.square?4:Math.min(18,root.look.round)
        color:active?root.tint:hot.hovered?Qt.lighter(root.look.raised,1.15):root.look.raised
        Caption {id:word;anchors.centerIn:parent;text:pill.title;font.pixelSize:13;font.weight:600;color:pill.active?root.look.onAccent:root.look.ink}
        HoverHandler {id:hot;cursorShape:Qt.PointingHandCursor}
        TapHandler {onTapped:{root.byHover=false;pill.pressed()}}
        Behavior on color { ColorAnimation {duration:120} }
    }
    function stamp(n){
        const seconds=Math.max(0,Math.floor(n||0))
        return Math.floor(seconds/60)+":"+String(seconds%60).padStart(2,"0")
    }
    property int light:0
    function setLight(n){
        light=n
        run(["sh","-c",'if command -v brightnessctl >/dev/null; then brightnessctl set "$1%"; elif test -x "$HOME/.config/hypr/level"; then "$HOME/.config/hypr/level" light "$1" quiet; fi',"hyprcus",String(n)])
    }
    Process {
        id:readLight
        command:["sh","-c","for d in /sys/class/backlight/*; do test -r $d/brightness || continue; echo $((100 * $(cat $d/brightness) / $(cat $d/max_brightness))); break; done"]
        stdout:StdioCollector {onStreamFinished:root.light=Number(text.trim())}
    }
    Variants {
        id:panels
        // The notch shows its own panels.
        model:!root.notch&&root.main?[root.main]:[]
        PanelWindow {
            id:overlay
            required property var modelData
            screen:modelData
            visible:root.panel!==""
            function open_() {if(root.panel==="apps")launcher.open();else if(root.picking)picker.open()}
            color:"transparent"
            WlrLayershell.namespace:root.ns+"-controls"
            WlrLayershell.layer:WlrLayer.Overlay
            WlrLayershell.keyboardFocus:root.byHover?WlrKeyboardFocus.None:WlrKeyboardFocus.Exclusive
            exclusionMode:ExclusionMode.Ignore
            anchors {top:true;bottom:true;left:true;right:true}
            onVisibleChanged:if(visible){if(card.visible)card.forceActiveFocus();unfold.restart()}
            MouseArea {anchors.fill:parent;onClicked:root.panel=""}
            Inbox {shell:root;visible:root.panel==="notifications"}
            Switcher {id:picker;shell:root;visible:root.picking}
            Launcher {
                id:launcher;look:root.look
                onDismiss:root.panel=""
                visible:root.panel==="apps"
                anchors.centerIn:parent
                compact:root.t.launcher==="list"
                width:Math.min(parent.width-32, compact?520:684)
                height:Math.min(parent.height-36,compact?519:511)
            }
            Rectangle {
                id:card
                visible:!root.picking&&root.panel!=="apps"&&root.panel!=="notifications"
                width:Math.min(494,parent.width-32)
                height:Math.min(parent.height-40,root.panel==="themes"?352:root.panel==="calendar"?384:root.panel==="media"?root.canScrub?174:134:root.panel===root.page?330:controls.implicitHeight+92)
                x:root.vertical?(root.edge==="left"?Math.min(88,parent.width-width-12):Math.max(12,parent.width-width-88)):root.style==="retro"?12:(parent.width-width)/2
                y:root.vertical?(parent.height-height)/2:root.bottom?parent.height-height-7:7
                radius:root.square?6:root.look.round;color:root.look.bg;border.color:root.style==="cyberpunk"?root.accent:root.look.line
                transformOrigin:root.bottom?Item.Bottom:Item.Top
                NumberAnimation {id:unfold;target:card;property:"scale";from:.76;to:1;duration:root.t.speed?265:0;easing.type:Easing.OutCubic}
                Behavior on height {NumberAnimation {duration:root.t.speed?180:0;easing.type:Easing.OutCubic}}
                MouseArea {anchors.fill:parent}
                HoverHandler {id:inside}
                Timer {interval:450;running:overlay.visible&&root.byHover&&!inside.hovered;onTriggered:root.panel=""}
                Keys.onPressed:e=>{
                    if(e.key===Qt.Key_Escape){root.panel="";e.accepted=true;return}
                }
                RowLayout {
                    id:tabs
                    visible:root.panel!=="media"
                    anchors {left:parent.left;right:parent.right;top:parent.top;margins:19}
                    spacing:7
                    Repeater {
                        model:[...(root.player?["Media"]:[]),...(root.feature?[root.feature]:[]),"Controls","Themes"]
                        Rectangle {
                            required property string modelData
                            property bool current:root.panel===modelData.toLowerCase()
                            implicitWidth:tabName.implicitWidth+12;implicitHeight:32;color:"transparent"
                            Caption {id:tabName;anchors.centerIn:parent;text:parent.modelData;font.weight:600;font.pixelSize:13;color:parent.current?root.tint:root.look.muted}
                            Rectangle {anchors.bottom:parent.bottom;anchors.horizontalCenter:parent.horizontalCenter;width:tabName.width;height:2;color:root.tint;visible:parent.current}
                            HoverHandler {cursorShape:Qt.PointingHandCursor}
                            TapHandler {onTapped:root.show(parent.modelData.toLowerCase())}
                        }
                    }
                    Item {Layout.fillWidth:true}
                    Pill {title:"×";onPressed:root.panel=""}
                }
                Item {
                    anchors {top:root.panel==="media"?parent.top:tabs.bottom;topMargin:20;left:parent.left;right:parent.right;bottom:parent.bottom;leftMargin:24;rightMargin:24;bottomMargin:20}
                    ColumnLayout {
                        anchors.fill:parent;visible:root.panel==="focus"
                        Caption {text:root.counting?"FOCUS SESSION":root.remaining?"READY WHEN YOU ARE":"SESSION COMPLETE";font.letterSpacing:3;font.pixelSize:11;color:root.tint;Layout.alignment:Qt.AlignHCenter}
                        Caption {text:root.stamp(root.remaining);font.pixelSize:70;font.weight:300;Layout.alignment:Qt.AlignHCenter}
                        Row {Layout.alignment:Qt.AlignHCenter;spacing:8
                            Pill {title:root.counting?"Pause":"Start";active:true;onPressed:root.toggleFocus()}
                            Repeater {model:[5,25,50];Pill {required property int modelData;title:modelData+" min";onPressed:{root.counting=false;root.remaining=modelData*60}}}
                        }
                    }
                    ColumnLayout {
                        anchors.fill:parent;visible:root.panel==="calendar"
                        property date month:clock.date
                        id:calendar
                        RowLayout {
                            Caption {Layout.fillWidth:true;text:Qt.formatDateTime(calendar.month,"MMMM yyyy");font.pixelSize:22}
                            Pill {title:"‹";onPressed:calendar.month=new Date(calendar.month.getFullYear(),calendar.month.getMonth()-1,1)}
                            Pill {title:"Today";onPressed:calendar.month=clock.date}
                            Pill {title:"›";onPressed:calendar.month=new Date(calendar.month.getFullYear(),calendar.month.getMonth()+1,1)}
                        }
                        GridLayout {
                            columns:7;Layout.fillWidth:true;Layout.fillHeight:true
                            Repeater {
                                model:49
                                Rectangle {
                                    required property int index
                                    readonly property date day:new Date(calendar.month.getFullYear(),calendar.month.getMonth(),index-6-(new Date(calendar.month.getFullYear(),calendar.month.getMonth(),1).getDay()+6)%7)
                                    property bool today:index>=7&&day.toDateString()===clock.date.toDateString()
                                    Layout.fillWidth:true;Layout.fillHeight:true;radius:8;color:today?root.tint:"transparent"
                                    Caption {anchors.centerIn:parent;text:parent.index<7?["M","T","W","T","F","S","S"][parent.index]:parent.day.getDate();color:parent.today?root.look.onAccent:parent.index<7?root.tint:parent.day.getMonth()===calendar.month.getMonth()?root.look.ink:root.look.muted}
                                }
                            }
                        }
                    }
                    ListView {
                        anchors.fill:parent;clip:true;visible:root.panel==="windows";spacing:4
                        model:visible?root.windows:[]
                        Caption {anchors.centerIn:parent;visible:!root.windows.length;text:"No open windows"}
                        delegate:Rectangle {
                            required property var modelData
                            width:ListView.view.width;height:47;radius:5;color:rowHover.hovered?root.look.raised:root.look.surface
                            Caption {anchors.fill:parent;anchors.margins:12;text:parent.modelData?.title||parent.modelData?.appId||"Window";verticalAlignment:Text.AlignVCenter}
                            HoverHandler {id:rowHover;cursorShape:Qt.PointingHandCursor}
                            TapHandler {onTapped:{const w=parent.modelData;root.panel="";w?.activate()}}
                        }
                    }
                    GridLayout {
                        anchors.fill:parent;visible:root.panel==="desktops";columns:5
                        Repeater {
                            model:root.t.workspace_count
                            Rectangle {
                                required property int index
                                Layout.fillWidth:true;Layout.fillHeight:true;radius:12
                                color:Hyprland.focusedWorkspace?.id===index+1?root.tint:spaceHover.hovered?root.look.raised:root.look.surface
                                Caption {anchors.centerIn:parent;text:String(parent.index+1).padStart(2,"0");font.pixelSize:24;color:Hyprland.focusedWorkspace?.id===parent.index+1?root.look.onAccent:root.look.ink}
                                HoverHandler {id:spaceHover;cursorShape:Qt.PointingHandCursor}
                                TapHandler {onTapped:{root.visit(parent.index+1);root.panel=""}}
                            }
                        }
                    }
                    GridLayout {
                        anchors.fill:parent;visible:root.panel==="start"
                        columns:1
                        Repeater {
                            model:["apps","files","terminal","appearance","next"]
                            Rectangle {
                                required property string modelData
                                Layout.fillWidth:true;Layout.fillHeight:true
                                color:tileHover.hovered?root.tint:Qt.alpha(root.tint,.11);radius:root.style==="retro"?0:17
                                Caption {
                                    anchors.centerIn:parent
                                    text:({apps:"Applications",files:"Files",terminal:"Terminal",appearance:"Edit theme",controls:"Controls",next:"Next theme"})[parent.modelData]
                                    font.family:root.look.family;color:tileHover.hovered?root.look.onAccent:root.look.ink
                                }
                                HoverHandler {id:tileHover;cursorShape:Qt.PointingHandCursor}
                                TapHandler {onTapped:root.action(parent.modelData)}
                            }
                        }
                    }
                    ColumnLayout {
                        anchors.fill:parent;visible:root.panel==="system";spacing:9
                        Caption {text:"MEMORY   //   "+root.ram;font.family:"Monospace";color:root.tint;font.pixelSize:21}
                        Row {
                            spacing:3
                            Repeater {model:40;Rectangle {required property int index;width:8;height:42;color:index*2.5<parseInt(root.ram)?root.tint:root.look.raised}}
                        }
                        Caption {text:"CLIENTS   "+root.windows.length+"     WORKSPACE   "+(Hyprland.focusedWorkspace?.id??1);font.family:"Monospace";color:root.t.palette[4]}
                        Pill {title:"Switch window";onPressed:root.show("windows")}
                    }
                    Player {
                        width:parent.width;visible:root.panel==="media"&&!!root.player
                        shell:root;full:true
                    }
                    Controls {
                        id:controls
                        width:parent.width;visible:root.panel==="controls";shell:root
                    }
                }
            }
        }
    }
    Variants {
        id:notches
        model:root.notch&&root.main?[root.main]:[]
        Notch {
            required property var modelData
            screen:modelData;shell:root;levels:dynamicIsland;now:clock.date
        }
    }
}
