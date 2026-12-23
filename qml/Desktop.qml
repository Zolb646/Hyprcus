import QtQuick
import QtQuick.Layouts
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
    readonly property var player: Mpris.players.values[0] ?? null
    readonly property var sink: Pipewire.defaultAudioSink
    property string panel: ""
    function run(args) { Quickshell.execDetached(args) }
    readonly property color tint: accent.hslLightness < .55 ? "#ececf3" : accent
    readonly property bool bottom: t.edge==="bottom"
    readonly property string title: player?.trackTitle || "Nothing playing"
    readonly property string bin: Quickshell.env("HC_BIN")
    property bool byHover:false
    property var choices:[]
    property int choice:0
    function show(page, hover=false){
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
        if(k==="themes"){show(k);return}
        if(k==="island"||k==="media"){show("media");return}
        panel=""
        switch(k) {
        case "apps": run([Quickshell.env("HC_BIN"),"launch","wofi"]); break
        case "files": run(["xdg-open",Quickshell.env("HOME")]); break
        case "terminal": run([Quickshell.env("HC_BIN"),"launch","foot"]); break
        case "next": run([Quickshell.env("HC_BIN"),"next"]); break
        case "appearance": run([Quickshell.env("HC_BIN"),"gallery"]); break
        case "alerts": run(["swaync-client","-t"]); break
        default: show("controls")
        }
    }
    readonly property bool needsStats: t.desktop==="stats" || t.modules.some(g=>g.includes("monitor"))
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
        radius: Math.min(root.t.radius,15)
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
        radius:Math.max(10,root.t.radius)
        color:Qt.alpha(root.bg,root.t.alpha)
        border.color:Qt.alpha(root.fg,.14)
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
                                    selected:Hyprland.focusedWorkspace?.id===index+1
                                    label:root.t.indicator==="numbers"?String(index+1):root.t.indicator==="dots"?"•":"─"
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
                                if(key==="themes") return group.upright||bar.width<1300?"◈":"◈   Themes"
                                if(key==="monitor") return root.ram
                                if(key==="battery") return UPower.displayDevice?.isPresent?Math.round(100*UPower.displayDevice.percentage)+"%":"AC"
                                if(key==="clock") return Qt.formatDateTime(clock.date,"HH:mm")
                                if(key==="title") return group.upright?"◈":(Hyprland.activeToplevel?.title??"Desktop").slice(0,22)
                                if(key==="island") return group.upright?"♫":"♫   "+(root.player?.trackTitle || "Media").slice(0,32)
                                if(key==="sound"&&root.sink?.audio) return (group.upright?"":"◖  ")+Math.round(root.sink.audio.volume*100)+"%"
                                return icons[key]??key
                            }
                            onClicked:root.action(partLoader.modelData)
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
            visible:root.t.desktop!=="none";anchors.right:parent.right;anchors.rightMargin:110;anchors.verticalCenter:parent.verticalCenter
            Text {text:Qt.formatDateTime(clock.date,"dddd   d MMMM").toUpperCase();font.letterSpacing:2;color:root.fg}
            Text {text:root.t.desktop==="stats"?"RAM   "+root.ram:root.t.desktop==="media"?(root.player?.trackTitle||"Media").slice(0,22):Qt.formatDateTime(clock.date,"HH:mm");font.pixelSize:root.t.desktop==="clock"?72:32;color:root.fg;font.weight:300;textFormat:Text.PlainText}
        }
    }
    PanelWindow {
        id:bar
        Rectangle {
            id:notch
            visible:!root.vertical
            anchors.horizontalCenter:parent.horizontalCenter
            anchors.verticalCenter:parent.verticalCenter
            width:Math.min(parent.width*.38,root.player?346:216)
            Behavior on width {NumberAnimation {duration:240;easing.type:Easing.OutCubic}}
            height:38;radius:21;color:"#08080b"
            border.color:"#30ffffff"
            RowLayout {
                anchors.fill:parent;anchors.leftMargin:15;anchors.rightMargin:16;spacing:12
                Text {text:Qt.formatDateTime(clock.date,"HH:mm");font.pixelSize:14;font.weight:600;color:"white"}
                Rectangle {width:1;height:14;color:"#40ffffff"}
                Image {visible:status===Image.Ready;source:root.player?.trackArtUrl??"";sourceSize.width:48;Layout.preferredWidth:24;Layout.preferredHeight:24;fillMode:Image.PreserveAspectCrop}
                Text {text:root.player?root.title:root.t.name;color:"#ededf4";font.pixelSize:13;Layout.fillWidth:true;elide:Text.ElideRight;textFormat:Text.PlainText}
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
        implicitWidth:root.vertical?Math.max(72,root.t.height):1
        implicitHeight:root.vertical?1:Math.max(40,root.t.height)
        Repeater {
            model:root.t.modules
            Group {
                required property var modelData
                required property int index
                visible:root.vertical || index!==1
                parts: {
                    const items=modelData.filter(k=>root.vertical||k!=="clock")
                    if(index!==0)return items
                    const extra=root.vertical?[]:root.t.modules[1].filter(k=>!["island","media","clock"].includes(k))
                    return ["themes",...items,...extra]
                }
                scale:!root.vertical&&width>parent.width*.295?parent.width*.295/width:1
                transformOrigin:index===0?Item.Left:Item.Right
                x:(parent.width-width)*(root.vertical?.5:index/2)
                y:(parent.height-height)*(root.vertical?index/2:.5)
            }
        }
    }
    PanelWindow {
        visible:root.t.dock!=="off"
        WlrLayershell.namespace:root.ns+"-dock"
        color:"transparent"
        anchors {bottom:root.t.dock==="bottom";left:root.t.dock==="left";right:root.t.dock==="right"}
        margins {bottom:10;left:10;right:10}
        implicitWidth:dock.width;implicitHeight:dock.height
        Group {id:dock;parts:root.t.pins;upright:root.t.dock!=="bottom"}
    }
    component Caption: Text {
        color:"#f6f6fa";font.family:"Sans";font.pixelSize:14;elide:Text.ElideRight;textFormat:Text.PlainText
    }
    component Pill: Rectangle {
        id:pill
        property string title
        property bool active:false
        signal pressed()
        implicitWidth:word.implicitWidth+30;implicitHeight:35;radius:18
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
        Rectangle {
            id:card
            width:Math.min(494,parent.width-32)
            height:Math.min(parent.height-40,root.panel==="themes"?352:root.panel==="media"&&root.player?.lengthSupported?326:288)
            anchors.horizontalCenter:parent.horizontalCenter
            y:root.bottom?parent.height-height-7:7
            radius:30;color:"#09090c";border.color:"#35353c"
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
                anchors {left:parent.left;right:parent.right;top:parent.top;margins:19}
                spacing:7
                Repeater {
                    model:["Media","Controls","Themes"]
                    Pill {required property string modelData;title:modelData;active:root.panel===modelData.toLowerCase();onPressed:root.show(modelData.toLowerCase())}
                }
                Item {Layout.fillWidth:true}
                Pill {title:"×";onPressed:root.panel=""}
            }
            Item {
                anchors {top:tabs.bottom;topMargin:18;left:parent.left;right:parent.right;bottom:parent.bottom;leftMargin:24;rightMargin:24;bottomMargin:20}
                ColumnLayout {
                    anchors.fill:parent;visible:root.panel==="media";spacing:10
                    RowLayout {
                        spacing:18
                        Rectangle {
                            Layout.preferredWidth:100;Layout.preferredHeight:100;radius:18;color:"#23232b"
                            Caption {anchors.centerIn:parent;text:"♫";font.pixelSize:38;color:root.tint}
                            Image {anchors.fill:parent;source:root.player?.trackArtUrl??"";sourceSize.width:220;fillMode:Image.PreserveAspectCrop;asynchronous:true}
                        }
                        ColumnLayout {
                            spacing:6
                            Caption {text:root.title;Layout.fillWidth:true;font.pixelSize:18;font.weight:600}
                            Caption {text:root.player?.trackArtist||root.player?.identity||"Open a music or video player";Layout.fillWidth:true;color:"#aaaab6";font.pixelSize:13}
                            Row {
                                spacing:8
                                Pill {title:"◀◀";onPressed:root.player?.previous()}
                                Pill {title:root.player?.isPlaying?"Pause":"Play";active:true;onPressed:root.player?.togglePlaying()}
                                Pill {title:"▶▶";onPressed:root.player?.next()}
                            }
                        }
                    }
                    RowLayout {
                        visible:!!root.player?.lengthSupported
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
                    Level {volume:true;Layout.fillWidth:true}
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
