import QtQuick
import QtQuick.Layouts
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
    function action(k) {
        switch(k) {
        case "apps": run([Quickshell.env("HC_BIN"),"launch","wofi"]); break
        case "files": run(["xdg-open",Quickshell.env("HOME")]); break
        case "terminal": run([Quickshell.env("HC_BIN"),"launch","foot"]); break
        case "next": run([Quickshell.env("HC_BIN"),"next"]); break
        case "appearance": run([Quickshell.env("HC_BIN"),"gallery"]); break
        case "alerts": run(["swaync-client","-t"]); break
        default: panel=panel===k?"":k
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
        Text { id: txt; anchors.centerIn: parent; text:chip.label; color:chip.selected?root.bg:root.fg; font.family:root.t.font; font.pixelSize:13; font.weight:600; textFormat:Text.PlainText }
        HoverHandler { id:hover; cursorShape:Qt.PointingHandCursor }
        TapHandler { onTapped: chip.clicked() }
    }
    component Group: Rectangle {
        id: group
        required property var parts
        property bool upright:root.vertical
        implicitWidth: grid.implicitWidth+14
        implicitHeight:grid.implicitHeight+8
        radius:root.t.radius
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
                                const icons={apps:"⠿",settings:"⚙",terminal:">_",files:"▤",appearance:"◈",alerts:"◇",light:"☀",media:"♫",sound:"◖",battery:"BAT",monitor:"SYS"}
                                if(key==="monitor") return root.ram
                                if(key==="battery") return UPower.displayDevice?.isPresent?Math.round(100*UPower.displayDevice.percentage)+"%":"AC"
                                if(key==="clock") return Qt.formatDateTime(clock.date,"HH:mm")
                                if(key==="title") return group.upright?"◈":(Hyprland.activeToplevel?.title??"Desktop").slice(0,22)
                                if(key==="island") return group.upright?"♫":"♫   "+(root.player?.trackTitle || "Media").slice(0,32)
                                if(key==="sound"&&root.sink?.audio) return Math.round(root.sink.audio.volume*100)+"%"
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
                parts:modelData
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
    PanelWindow {
        visible:root.panel!==""
        WlrLayershell.namespace:root.ns+"-controls"
        color:"transparent"; implicitWidth:324;implicitHeight:116+40*root.t.quick.length
        anchors {top:root.t.edge!=="bottom";bottom:root.t.edge==="bottom";left:root.t.panel==="left";right:root.t.panel==="right"}
        margins {top:12;bottom:12;left:12;right:12}
        Rectangle {
            anchors.fill:parent;radius:root.t.radius;color:root.bg
            scale:root.panel?1:.9
            Behavior on scale {NumberAnimation{duration:root.t.speed*40;easing.type:Easing.OutCubic}}
            Column {
                anchors.centerIn:parent;spacing:10
                Text {text:(root.player?.trackTitle||root.t.name).slice(0,24);color:root.accent;font.pixelSize:18;textFormat:Text.PlainText}
                Repeater {
                    model:root.t.quick
                    delegate:Row {
                        required property string modelData
                        property bool volume:modelData==="volume"
                        property bool light:modelData==="brightness"
                        property bool media:modelData==="media"
                        Chip {visible:parent.media;label:"Previous";onClicked:root.player?.previous()}
                        Chip {visible:parent.media;label:root.player?.isPlaying?"Pause":"Play";onClicked:root.player?.togglePlaying()}
                        Chip {visible:parent.media;label:"Next";onClicked:root.player?.next()}
                        Chip {visible:parent.light||parent.volume;label:parent.light?"Brightness −":"Volume −";onClicked:root.run(parent.light?["brightnessctl","set","5%-"]:["wpctl","set-volume","@DEFAULT_AUDIO_SINK@","5%-"])}
                        Chip {visible:parent.light||parent.volume;label:"+";onClicked:root.run(parent.light?["brightnessctl","set","+5%"]:["wpctl","set-volume","-l","1","@DEFAULT_AUDIO_SINK@","5%+"])}
                        Chip {visible:!parent.light&&!parent.volume&&!parent.media;label:parent.modelData==="next"?"Next theme":parent.modelData==="apps"?"Applications":"Appearance";onClicked:root.action(parent.modelData)}
                    }
                }
                Chip {label:"Close";onClicked:root.panel=""}
            }
        }
    }
}
