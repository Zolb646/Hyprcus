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
    readonly property color bg: t.palette[0]
    readonly property color fg: t.palette[2]
    readonly property color accent: t.palette[3]
    readonly property bool vertical: ["left","right"].includes(t.edge)
    readonly property string style: t.pattern
    readonly property var player: Mpris.players.values.find(p => p.isPlaying && p.trackTitle?.trim() && p.trackTitle.trim().toLowerCase()!=="nothing playing") ?? null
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
        return parts.filter(k=>!["media","island"].includes(k)||!!player)
    }
    readonly property var sink: Pipewire.defaultAudioSink
    property string panel: ""
    function run(args) { Quickshell.execDetached(args) }
    readonly property color tint: accent.hslLightness < .55 ? "#ececf3" : accent
    readonly property bool bottom: t.edge==="bottom"
    readonly property string title: player?.trackTitle || ""
    readonly property string bin: Quickshell.env("HC_BIN")
    property bool byHover:false
    property var choices:[]
    property int choice:0
    function show(page, hover=false){
        if(page==="launch"||page==="apps"){
            byHover=false
            panel="apps"
            Qt.callLater(()=>launcher.open())
            return
        }
        if(page==="media"&&!player)return
        byHover=hover
        panel=page
        if(page==="themes"&&!catalog.running)catalog.running=true
    }
    function switchTo(i){
        if(i<0||i>=choices.length)return
        run([bin,"apply",choices[i].key])
        panel=""
    }
    IpcHandler {
        target:"island"
        function apps():void {if(root.panel==="apps")root.panel="";else root.show("apps")}
        function feature():void {root.show(root.page||"controls")}
        function themes():void {root.show("themes")}
        function media():void {root.show("media")}
        function close():void {root.panel=""}
    }
    Process {
        id:catalog;command:[root.bin,"catalog"]
        stdout:StdioCollector {onStreamFinished:if(text){
            root.choices=JSON.parse(text)
            root.choice=Math.max(0,root.choices.findIndex(x=>x.theme.name===root.t.name))
        }}
    }
    function action(k) {
        if(k==="feature"){show(page);return}
        if(k==="themes"){show(k);return}
        if(k==="island"||k==="media"){show("media");return}
        panel=""
        switch(k) {
        case "apps": show("apps"); break
        case "files": run(["xdg-open",Quickshell.env("HOME")]); break
        case "terminal": run([Quickshell.env("HC_BIN"),"launch","foot"]); break
        case "next": run([Quickshell.env("HC_BIN"),"next"]); break
        case "appearance": run([Quickshell.env("HC_BIN"),"gallery"]); break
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
        Text { id: txt; anchors.centerIn: parent; text:chip.label; color:chip.selected?root.bg:root.fg; font.family:root.t.font; font.pixelSize:13; font.weight:500; textFormat:Text.PlainText }
        HoverHandler { id:hover; cursorShape:Qt.PointingHandCursor }
        TapHandler { onTapped: chip.clicked() }
    }
    component Group: Rectangle {
        id: group
        required property var parts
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
                                    readonly property bool current:Hyprland.focusedWorkspace?.id===index+1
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
                                    onClicked: Hyprland.dispatch("workspace "+(index+1))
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
                                if(key==="themes") return group.upright||bar.width<1300?"◈":"◈   Themes"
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
    PanelWindow {
        WlrLayershell.namespace:root.ns+"-wall"
        WlrLayershell.layer:WlrLayer.Background
        exclusionMode:ExclusionMode.Ignore
        anchors {left:true;right:true;top:true;bottom:true}
        Image {anchors.fill:parent;source:"file://"+Quickshell.env("HC_WALL");fillMode:Image.PreserveAspectCrop}
        Column {
            visible:root.t.desktop!=="none" && (root.t.desktop!=="media"||!!root.player);anchors.right:parent.right;anchors.rightMargin:110;anchors.verticalCenter:parent.verticalCenter
            Text {text:Qt.formatDateTime(clock.date,"dddd   d MMMM").toUpperCase();font.letterSpacing:2;color:root.fg}
            Text {text:root.t.desktop==="stats"?"RAM   "+root.ram:root.t.desktop==="media"?root.title.slice(0,22):Qt.formatDateTime(clock.date,"HH:mm");font.pixelSize:root.t.desktop==="clock"?72:32;color:root.fg;font.weight:300;textFormat:Text.PlainText}
        }
    }
    PanelWindow {
        id:bar
        readonly property bool lake:root.style==="stillwater"&&!root.vertical
        readonly property bool bone:root.style==="ossuary"&&root.vertical
        Loader {anchors.fill:parent;active:bar.bone;sourceComponent:Component {BoneRail {shell:root;now:clock.date}}}
        LakeBar {visible:bar.lake;anchors.centerIn:parent;shell:root;now:clock.date;scale:Math.min(1,parent.width/width)}
        Rectangle {
            anchors.fill:parent
            visible:root.style==="retro"||root.style==="productivity"
            color:root.style==="retro"?root.t.palette[1]:root.bg
            border.width:1;border.color:Qt.alpha(root.fg,.18)
        }
        Row {
            visible:root.style==="retro"&&!root.vertical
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
        Rectangle {
            id:notch
            visible:!root.vertical&&root.islandMode&&!!root.player&&root.panel!=="media"
            anchors.horizontalCenter:parent.horizontalCenter
            anchors.verticalCenter:parent.verticalCenter
            width:Math.min(parent.width*.38,346)
            Behavior on width {NumberAnimation {duration:240;easing.type:Easing.OutCubic}}
            height:38;radius:21;color:"#08080b"
            border.color:"#30ffffff"
            RowLayout {
                anchors.fill:parent;anchors.leftMargin:15;anchors.rightMargin:16;spacing:12
                Text {text:Qt.formatDateTime(clock.date,"HH:mm");font.pixelSize:14;font.weight:600;color:"white"}
                Rectangle {width:1;height:14;color:"#40ffffff"}
                Image {visible:status===Image.Ready;source:root.player?.trackArtUrl??"";sourceSize.width:48;Layout.preferredWidth:24;Layout.preferredHeight:24;fillMode:Image.PreserveAspectCrop}
                Text {text:root.title;color:"#ededf4";font.pixelSize:13;Layout.fillWidth:true;elide:Text.ElideRight;textFormat:Text.PlainText}
                Row {
                    spacing:3
                    Repeater {
                        model:5
                        Rectangle {
                            required property int index
                            width:3;height:[6,13,18,10,6][index];radius:2;color:root.tint
                            anchors.verticalCenter:parent.verticalCenter
                            SequentialAnimation on scale {
                                running:!!root.player?.isPlaying&&root.t.speed>0;loops:Animation.Infinite
                                NumberAnimation {to:.45;duration:240+index*51}
                                NumberAnimation {to:1;duration:310-index*32}
                            }
                        }
                    }
                }
            }
            HoverHandler {id:overNotch;cursorShape:Qt.PointingHandCursor}
            Timer {running:overNotch.hovered&&!root.panel;interval:320;onTriggered:root.show("media",true)}
            TapHandler {onTapped:root.show("media")}
        }
        WlrLayershell.namespace:root.ns+"-bar"
        color:"transparent"
        anchors {left:root.t.edge!=="right";right:root.t.edge!=="left";top:root.t.edge!=="bottom";bottom:root.t.edge!=="top"}
        margins {top:root.t.margin;bottom:root.t.margin;left:root.t.margin;right:root.t.margin}
        implicitWidth:root.vertical?Math.max(bar.bone?44:72,root.t.height):1
        implicitHeight:root.vertical?1:Math.max(40,root.t.height)
        Repeater {
            model:bar.lake||bar.bone?[]:root.t.modules
            Group {
                required property var modelData
                required property int index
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
                    if((!hasMedia||root.style==="retro")&&root.player&&!keys.includes("media"))keys=["media",...keys]
                    return keys
                }
                scale:!root.vertical&&width>parent.width*.295?parent.width*.295/width:1
                transformOrigin:index===0?Item.Left:Item.Right
                x:(parent.width-width)*(root.vertical?.5:index/2)
                y:(parent.height-height)*(root.vertical?index/2:.5)
            }
        }
    }
    PanelWindow {
        visible:root.t.dock!=="off"&&root.modules(root.t.pins).length>0
        WlrLayershell.namespace:root.ns+"-dock"
        color:"transparent"
        anchors {bottom:root.t.dock==="bottom";left:root.t.dock==="left";right:root.t.dock==="right"}
        margins {bottom:10;left:10;right:10}
        implicitWidth:dock.width;implicitHeight:dock.height
        Dock {
            id:dock
            pins:root.modules(root.t.pins)
            vertical:root.t.dock!=="bottom"
            accent:root.tint
            background:root.bg
            animate:root.t.speed>0
            onLaunch:key=>root.action(key)
        }
    }
    component Caption: Text {
        color:"#f6f6fa";font.family:"Sans";font.pixelSize:14;elide:Text.ElideRight;textFormat:Text.PlainText
    }
    component Pill: Rectangle {
        id:pill
        property string title
        property bool active:false
        signal pressed()
        implicitWidth:word.implicitWidth+30;implicitHeight:35;radius:root.square?4:18
        color:active?root.tint:hot.hovered?"#36363f":"#202025"
        Caption {id:word;anchors.centerIn:parent;text:pill.title;font.pixelSize:13;font.weight:600;color:pill.active?"#121217":"#eeeeef"}
        HoverHandler {id:hot;cursorShape:Qt.PointingHandCursor}
        TapHandler {onTapped:{root.byHover=false;pill.pressed()}}
        Behavior on color { ColorAnimation {duration:120} }
    }
    function stamp(n){
        const seconds=Math.max(0,Math.floor(n||0))
        return Math.floor(seconds/60)+":"+String(seconds%60).padStart(2,"0")
    }
    property int light:0
    Process {
        id:readLight
        command:["sh","-c","for d in /sys/class/backlight/*; do test -r $d/brightness || continue; echo $((100 * $(cat $d/brightness) / $(cat $d/max_brightness))); break; done"]
        stdout:StdioCollector {onStreamFinished:root.light=Number(text.trim())}
    }
    component Transport: Rectangle {
        id:control
        required property string kind
        property bool pause:kind==="pause"
        implicitWidth:pause?42:34;implicitHeight:implicitWidth
        color:pause?root.tint:buttonHover.hovered?"#35353e":"transparent"
        radius:width/2
        Canvas {
            anchors.centerIn:parent;width:18;height:18
            rotation:control.kind==="previous"?180:0
            onPaint:{
                const c=getContext("2d")
                c.fillStyle=control.pause?"#111114":"#f9f9ff"
                if(control.pause){
                    c.fillRect(3,2,4,14);c.fillRect(11,2,4,14)
                }else{
                    c.beginPath();c.moveTo(2,2);c.lineTo(13,9);c.lineTo(2,16);c.fill()
                    c.fillRect(13,2,3,14)
                }
            }
        }
        HoverHandler {id:buttonHover;cursorShape:Qt.PointingHandCursor}
        TapHandler {onTapped:{
            if(control.pause)root.player?.pause()
            else if(control.kind==="previous")root.player?.previous()
            else root.player?.next()
        }}
    }
    component Level: RowLayout {
        id:level
        property bool volume:false
        spacing:12
        Caption {text:level.volume?"Volume":"Brightness";Layout.preferredWidth:88;font.pixelSize:13;color:"#c1c1ca"}
        Slider {
            id:slider
            Layout.fillWidth:true;from:level.volume?0:1;to:100;stepSize:1
            value:level.volume?Math.round(100*(root.sink?.audio?.volume??0)):root.light
            enabled:level.volume?!!root.sink?.audio:root.light>0
            onMoved:{
                root.byHover=false
                if(level.volume&&root.sink?.audio)root.sink.audio.volume=value/100
            }
            onPressedChanged:if(!pressed&&!level.volume){
                root.light=Math.round(value)
                root.run(["sh","-c",'if command -v brightnessctl >/dev/null; then brightnessctl set "$1%"; elif test -x "$HOME/.config/hypr/level"; then "$HOME/.config/hypr/level" light "$1" quiet; fi',"hyprcus",String(root.light)])
            }
            background:Rectangle {x:slider.leftPadding;y:slider.height/2-4;width:slider.availableWidth;height:8;radius:4;color:"#303037"
                Rectangle {width:parent.width*slider.visualPosition;height:8;radius:4;color:root.tint}}
            handle:Rectangle {width:14;height:14;radius:7;color:"white";x:slider.leftPadding+slider.visualPosition*(slider.availableWidth-width);y:(slider.height-height)/2}
        }
        Caption {text:slider.enabled?Math.round(slider.value)+"%":"—";Layout.preferredWidth:44;horizontalAlignment:Text.AlignRight;font.pixelSize:13}
    }
    PanelWindow {
        id:overlay
        visible:root.panel!==""
        color:"transparent"
        WlrLayershell.namespace:root.ns+"-controls"
        WlrLayershell.layer:WlrLayer.Overlay
        WlrLayershell.keyboardFocus:root.byHover?WlrKeyboardFocus.None:WlrKeyboardFocus.Exclusive
        exclusionMode:ExclusionMode.Ignore
        anchors {top:true;bottom:true;left:true;right:true}
        onVisibleChanged:if(visible){readLight.running=true;card.forceActiveFocus();unfold.restart()}
        MouseArea {anchors.fill:parent;onClicked:root.panel=""}
        Launcher {
            id:launcher;surface:bar.lake||bar.bone?root.bg:"#11131a"
            onDismiss:root.panel=""
            visible:root.panel==="apps"
            anchors.centerIn:parent
            compact:root.t.launcher==="list"
            width:Math.min(parent.width-32, compact?520:684)
            height:Math.min(parent.height-36,compact?519:511)
            accent:root.tint
        }
        Rectangle {
            id:card
            visible:root.panel!=="apps"
            width:Math.min(494,parent.width-32)
            height:Math.min(parent.height-40,root.panel==="themes"?352:root.panel==="calendar"?384:root.panel==="media"?root.canScrub?198:156:root.panel===root.page?330:248)
            x:root.vertical?(root.t.edge==="left"?88:parent.width-width-88):root.style==="retro"?12:(parent.width-width)/2
            y:root.vertical?(parent.height-height)/2:root.bottom?parent.height-height-7:7
            radius:bar.bone?10:root.square?6:26;color:bar.lake||bar.bone?root.bg:root.style==="zen"?"#241f1b":root.style==="nordic"?"#192432":root.style==="retro"?"#26223d":root.style==="cyberpunk"?"#100c1e":"#101115";border.color:root.style==="cyberpunk"?root.accent:"#39393f"
            transformOrigin:root.bottom?Item.Bottom:Item.Top
            NumberAnimation {id:unfold;target:card;property:"scale";from:.76;to:1;duration:root.t.speed?265:0;easing.type:Easing.OutCubic}
            Behavior on height {NumberAnimation {duration:root.t.speed?180:0;easing.type:Easing.OutCubic}}
            MouseArea {anchors.fill:parent}
            HoverHandler {id:inside}
            Timer {interval:450;running:overlay.visible&&root.byHover&&!inside.hovered;onTriggered:root.panel=""}
            Keys.onPressed:e=>{
                if(e.key===Qt.Key_Escape){root.panel="";e.accepted=true;return}
                if(root.panel!=="themes")return
                const offset=({[Qt.Key_Left]:-1,[Qt.Key_Right]:1,[Qt.Key_Up]:-4,[Qt.Key_Down]:4})[e.key]
                if(offset!==undefined){root.choice=Math.max(0,Math.min(root.choices.length-1,root.choice+offset));e.accepted=true}
                if(e.key===Qt.Key_Return){root.switchTo(root.choice);e.accepted=true}
                if(e.key>=Qt.Key_1&&e.key<=Qt.Key_9)root.switchTo(e.key-Qt.Key_1)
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
                        Caption {id:tabName;anchors.centerIn:parent;text:parent.modelData;font.weight:600;font.pixelSize:13;color:parent.current?root.tint:"#a9aab4"}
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
                                Caption {anchors.centerIn:parent;text:parent.index<7?["M","T","W","T","F","S","S"][parent.index]:parent.day.getDate();color:parent.today?root.bg:parent.index<7?root.tint:parent.day.getMonth()===calendar.month.getMonth()?"white":"#68717d"}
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
                        width:ListView.view.width;height:47;radius:5;color:rowHover.hovered?"#303b48":"#1b212b"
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
                            color:Hyprland.focusedWorkspace?.id===index+1?root.tint:spaceHover.hovered?"#36363d":"#222328"
                            Caption {anchors.centerIn:parent;text:String(parent.index+1).padStart(2,"0");font.pixelSize:24;color:Hyprland.focusedWorkspace?.id===parent.index+1?"#101014":"white"}
                            HoverHandler {id:spaceHover;cursorShape:Qt.PointingHandCursor}
                            TapHandler {onTapped:{Hyprland.dispatch("workspace "+(parent.index+1));root.panel=""}}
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
                                font.family:root.t.font;color:tileHover.hovered?root.bg:"white"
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
                        Repeater {model:40;Rectangle {required property int index;width:8;height:42;color:index*2.5<parseInt(root.ram)?root.tint:"#2c2043"}}
                    }
                    Caption {text:"CLIENTS   "+root.windows.length+"     WORKSPACE   "+(Hyprland.focusedWorkspace?.id??1);font.family:"Monospace";color:root.t.palette[4]}
                    Pill {title:"Switch window";onPressed:root.show("windows")}
                }
                ColumnLayout {
                    anchors.fill:parent;visible:root.panel==="media"&&!!root.player;spacing:6
                    RowLayout {
                        spacing:14
                        ClippingRectangle {
                            Layout.preferredWidth:76;Layout.preferredHeight:76;radius:14;color:Qt.alpha(root.tint,.12)
                            Caption {anchors.centerIn:parent;text:"♫";font.pixelSize:32;color:root.tint}
                            Image {anchors.fill:parent;source:root.player?.trackArtUrl??"";sourceSize.width:180;fillMode:Image.PreserveAspectCrop;asynchronous:true}
                        }
                        ColumnLayout {
                            spacing:5
                            Caption {text:"NOW PLAYING";font.pixelSize:9;font.letterSpacing:1.8;color:root.tint}
                            Caption {text:root.title;Layout.fillWidth:true;font.pixelSize:17;font.weight:600}
                            Caption {text:root.player?.trackArtist||root.player?.identity||"";Layout.fillWidth:true;color:"#aaaab6";font.pixelSize:12}
                        }
                        RowLayout {
                            spacing:2
                            Transport {kind:"previous";visible:!!root.player?.canGoPrevious}
                            Transport {kind:"pause";visible:!!root.player?.canPause}
                            Transport {kind:"next";visible:!!root.player?.canGoNext}
                        }
                    }
                    RowLayout {
                        visible:root.canScrub
                        Caption {text:root.stamp(seek.value);color:"#ababbb";font.pixelSize:11}
                        Slider {
                            id:seek
                            Layout.fillWidth:true
                            enabled:!!root.player?.canSeek
                            from:0;to:Math.max(1,root.player?.length??1)
                            value:root.player?.position??0
                            onPressedChanged:if(!pressed&&root.player?.canSeek)root.player.position=value
                            Timer {
                                interval:1000;repeat:true
                                running:overlay.visible&&root.panel==="media"&&!!root.player?.isPlaying&&!seek.pressed
                                onTriggered:seek.value=root.player.position
                            }
                            background:Rectangle {
                                x:seek.leftPadding;y:seek.height/2-2;width:seek.availableWidth;height:4;radius:2;color:"#37373d"
                                Rectangle {width:parent.width*seek.visualPosition;height:4;radius:2;color:root.tint}
                            }
                            handle:Rectangle {width:10;height:10;radius:5;color:root.tint;x:seek.leftPadding+seek.visualPosition*(seek.availableWidth-width);y:(seek.height-height)/2}
                        }
                        Caption {text:root.stamp(root.player?.length);color:"#ababbb";font.pixelSize:11}
                    }
                    RowLayout {
                        Level {volume:true;Layout.fillWidth:true;visible:!!root.sink?.audio}
                        Caption {visible:!root.sink?.audio;text:root.player?.identity||"";color:"#9b9ba6";font.pixelSize:12}
                        Item {Layout.fillWidth:true;visible:!root.sink?.audio}
                        Pill {title:"×";onPressed:root.panel=""}
                    }
                }
                ColumnLayout {
                    anchors.fill:parent;visible:root.panel==="controls"
                    Level {volume:true;Layout.fillWidth:true}
                    Level {Layout.fillWidth:true}
                    Row {
                        spacing:10
                        Pill {title:"Applications";onPressed:root.action("apps")}
                        Pill {title:"Edit theme";onPressed:root.action("appearance")}
                        Pill {title:"Next theme";onPressed:root.action("next")}
                    }
                }
                ColumnLayout {
                    anchors.fill:parent;visible:root.panel==="themes"
                    GridView {
                        id:tiles;Layout.fillWidth:true;Layout.fillHeight:true;clip:true;cellWidth:width/4;cellHeight:102
                        model:root.choices;currentIndex:root.choice
                        delegate:Item {
                            required property var modelData
                            required property int index
                            width:tiles.cellWidth;height:tiles.cellHeight
                            Rectangle {
                                anchors.fill:parent;anchors.margins:3;radius:12
                                color:over.hovered?"#33333c":"#1b1b21"
                                border.color:root.choice===index?root.tint:"transparent"
                                Image {x:7;y:7;width:parent.width-14;height:52;source:"file://"+modelData.image;sourceSize.width:208;fillMode:Image.PreserveAspectCrop}
                                Caption {anchors.horizontalCenter:parent.horizontalCenter;y:67;text:modelData.theme.name;font.pixelSize:12;width:parent.width-8;horizontalAlignment:Text.AlignHCenter}
                            }
                            HoverHandler {id:over;cursorShape:Qt.PointingHandCursor}
                            TapHandler {onTapped:root.switchTo(index)}
                        }
                    }
                    RowLayout {
                        Caption {Layout.fillWidth:true;text:"1–8   Switch     ·     Esc   Close";color:"#a7a7b4";font.pixelSize:12}
                        Pill {title:"Undo";onPressed:{root.panel="";root.run([root.bin,"rollback"])}}
                        Pill {title:"Edit";onPressed:root.action("appearance")}
                    }
                }
            }
        }
    }
}
