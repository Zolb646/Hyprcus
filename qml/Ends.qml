import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.UPower
import Quickshell.Wayland
import Quickshell.Widgets

// The quiet items at the two ends of the island's edge: workspaces and the focused
// window at the start, connection, sound, battery and clock at the finish.
Item {
    id: ends
    required property var shell
    required property var look
    required property date now
    property bool finish: false
    // The monitor this end is on: it marks that monitor's workspace.
    property var screen: null
    // Off while the island itself shows the time.
    property bool clock: true
    property string surface: "black"
    property Item frost: null
    readonly property bool vertical: shell.vertical
    readonly property bool far: ["bottom","right"].includes(shell.edge)
    readonly property int depth: vertical?46:32
    readonly property int pad: 14
    readonly property real span: Math.ceil((vertical?content.item?.implicitHeight:content.item?.implicitWidth)??0)
    // A computer without wifi, sound and battery has nothing to show here while the clock is off.
    readonly property bool empty: span===0
    // The length along the edge glides when the title changes; the first layout does not.
    property real reach: span+2*pad
    property bool settled: false
    Behavior on reach {enabled:ends.settled&&ends.look.pace>0;NumberAnimation {duration:ends.look.pace*.7;easing.type:Easing.OutCubic}}
    Timer {interval:400;running:true;onTriggered:ends.settled=true}
    implicitWidth: vertical?depth:reach
    implicitHeight: vertical?reach:depth
    function toggle(page) {
        if(shell.panel===page)shell.panel=""
        else shell.show(page)
    }
    // One outline for every corner of the screen: a runs along the edge from the corner, d into the screen.
    // Both concave ears lie outside the item, so they take no clicks.
    function outline() {
        const l=reach,d=depth,e=14,r=look.round<4?4:16
        const at=(a,b)=>{
            const s=finish?l-a:a,t=far?d-b:b
            return vertical?t+" "+s:s+" "+t
        }
        const turned=finish!==far!==vertical
        const arc=(n,sweep,a,b)=>"A"+n+" "+n+" 0 0 "+(sweep!==turned?1:0)+" "+at(a,b)
        return "M"+at(l+e,0)+arc(e,false,l,e)+"L"+at(l,d-r)+arc(r,true,l-r,d)
            +"L"+at(e,d)+arc(e,false,0,d+e)
    }
    // A side edge already has the rail behind it.
    Glass {
        anchors.fill:parent;visible:!ends.vertical&&!ends.empty
        rim:ends.outline()
        close:"L"+(ends.finish?ends.reach:0)+" "+(ends.far?ends.depth:0)+"Z"
        fill:ends.look.bg;ink:ends.look.ink;tint:ends.look.accent;surface:ends.surface
        frost:ends.frost;origin:Qt.point(ends.x,ends.y)
    }
    FontMetrics {id:metrics;font.family:ends.look.family;font.pixelSize:13;font.weight:600}
    // Every digit gets the room of the widest one, because not every font has tabular figures.
    readonly property real digit: {
        metrics.font.family
        return Math.max(...Array.from("0123456789",c=>metrics.advanceWidth(c)))
    }
    component Word: Text {
        color:ends.look.ink;font.family:ends.look.family;font.pixelSize:13;font.weight:600
        textFormat:Text.PlainText
    }
    component Sign: Text {color:ends.look.ink;font.family:ends.look.symbols;font.pixelSize:18}
    component Figures: Row {
        id:figures
        property string value
        property real size:13
        Repeater {
            model:figures.value.length
            Word {
                required property int index
                readonly property string mark:figures.value[index]??""
                text:mark;font.pixelSize:figures.size;horizontalAlignment:Text.AlignHCenter
                width:mark===":"?implicitWidth+1:Math.ceil(ends.digit*figures.size/13)
            }
        }
    }
    // Every status item opens the same page, so the whole end is one target, gaps and corner included.
    HoverHandler {enabled:ends.finish&&!ends.empty;cursorShape:Qt.PointingHandCursor}
    TapHandler {enabled:ends.finish&&!ends.empty;onTapped:ends.toggle("controls")}
    // A cell fills the whole depth, so the screen edge itself is a target.
    component Cell: Item {
        id:cell
        property real along:0
        // Extra room to click along the edge, so the padding up to the screen corner is not dead.
        property real before:0
        property real after:0
        property string name
        property alias hovered:over.hovered
        signal tapped()
        implicitWidth:ends.vertical?ends.depth:along
        implicitHeight:ends.vertical?along:ends.depth
        Accessible.role:Accessible.Button
        Accessible.name:name
        Item {
            x:ends.vertical?0:-cell.before;y:ends.vertical?-cell.before:0
            width:cell.width+(ends.vertical?0:cell.before+cell.after);height:cell.height+(ends.vertical?cell.before+cell.after:0)
            HoverHandler {id:over;enabled:!ends.finish;cursorShape:Qt.PointingHandCursor}
            TapHandler {enabled:!ends.finish;onTapped:cell.tapped()}
        }
    }
    component Line: Grid {columns:ends.vertical?1:99}
    // Clipped while the outline is still catching up with a longer title.
    Item {
        anchors.fill:parent;clip:true
        Loader {
            id:content
            x:ends.vertical?0:ends.finish?parent.width-width-ends.pad:ends.pad
            y:!ends.vertical?0:ends.finish?parent.height-height-ends.pad:ends.pad
            sourceComponent:ends.finish?status:places
        }
    }
    Component {
        id:places
        Line {
            id:start
            readonly property int current:ends.shell.room(ends.screen)
            readonly property var rooms:Hyprland.workspaces.values
            readonly property var numbers:{
                const all=new Set(Array.from({length:ends.shell.t.workspace_count},(_,i)=>i+1))
                for(const r of rooms)if(r.id>0)all.add(r.id)
                return [...all].sort((a,b)=>a-b)
            }
            // Known from the first moment, unlike Hyprland.activeToplevel, which waits for a focus change.
            readonly property var front:ToplevelManager.activeToplevel?.activated?ToplevelManager.activeToplevel:null
            readonly property string title:front?.title||front?.appId||""
            Line {
                id:marks
                Repeater {
                    // A plain count keeps the marks alive, so the pill can glide.
                    model:start.numbers.length
                    Cell {
                        id:spot
                        required property int index
                        readonly property int number:start.numbers[index]??0
                        readonly property var room:start.rooms.find(r=>r.id===number)??null
                        readonly property bool here:number===start.current
                        readonly property bool used:!!room?.toplevels.values.length
                        readonly property real long:here?20:used?7:5
                        readonly property real thick:here||used?7:5
                        along:here?30:17
                        before:index?0:ends.pad
                        after:app.visible||index<start.numbers.length-1?0:ends.pad
                        name:"Workspace "+number
                        onTapped:ends.shell.visit(number)
                        Behavior on along {enabled:ends.settled&&ends.look.pace>0;NumberAnimation {duration:ends.look.pace*.5;easing.type:Easing.OutCubic}}
                        Rectangle {
                            anchors.centerIn:parent;radius:Math.min(width,height)/2
                            width:ends.vertical?spot.thick:spot.long;height:ends.vertical?spot.long:spot.thick
                            color:spot.here?ends.look.accent:spot.room?.urgent?ends.look.second:spot.used||spot.hovered?ends.look.ink:Qt.alpha(ends.look.ink,.34)
                            Behavior on width {enabled:ends.look.pace>0;NumberAnimation {duration:ends.look.pace*.5;easing.type:Easing.OutCubic}}
                            Behavior on height {enabled:ends.look.pace>0;NumberAnimation {duration:ends.look.pace*.5;easing.type:Easing.OutCubic}}
                            Behavior on color {ColorAnimation {duration:ends.look.pace*.5}}
                        }
                    }
                }
            }
            Cell {
                id:app
                // Leaves the middle free for the widest page of the open island.
                readonly property real most:Math.max(80,Math.min(260,((ends.parent?.width??1280)-700)/2-start.numbers.length*17-13-2*ends.pad-10))
                visible:!!start.title;name:start.title;after:ends.pad
                along:ends.vertical?36:Math.ceil(Math.min(most,label.implicitWidth))+10
                onTapped:ends.toggle("overview")
                Word {
                    id:label
                    visible:!ends.vertical
                    x:10;width:parent.width-x;anchors.verticalCenter:parent.verticalCenter
                    text:start.title.replace(/\s+/g," ");elide:Text.ElideRight;font.weight:500
                    color:app.hovered?ends.look.ink:ends.look.muted
                }
                IconImage {
                    id:icon
                    readonly property string name:DesktopEntries.applications.values.length?DesktopEntries.heuristicLookup(start.front?.appId??"")?.icon??"":""
                    visible:ends.vertical&&!!source.toString()
                    anchors.horizontalCenter:parent.horizontalCenter;y:10
                    // Loaded on the main thread like every other app icon: Qt's icon lookup is not safe from two threads.
                    implicitSize:24
                    source:name.startsWith("/")?"file://"+name:name?Quickshell.iconPath(name,true):""
                }
                Sign {
                    visible:ends.vertical&&!icon.visible
                    anchors.centerIn:icon;text:"\ue069";font.pixelSize:22;color:ends.look.muted
                }
            }
        }
    }
    Component {
        id:status
        Line {
            id:line
            readonly property var audio:ends.shell.sink?.audio??null
            readonly property var battery:UPower.displayDevice
            readonly property real charge:battery?.percentage??0
            readonly property bool plugged:[UPowerDeviceState.Charging,UPowerDeviceState.FullyCharged,UPowerDeviceState.PendingCharge].includes(battery?.state)
            readonly property bool low:!plugged&&charge<.16
            spacing:ends.vertical?6:10
            // Only read for its wifi device. A build without these modules just has no wifi item.
            Loader {
                id:radios
                visible:false
                Component.onCompleted:setSource("Radios.qml",{look:Qt.binding(()=>ends.look)})
            }
            Cell {
                readonly property var wifi:radios.item?.wifi??null
                readonly property var network:wifi?.networks.values.find(n=>n.connected)??null
                readonly property real strength:network?.signalStrength??0
                visible:!!wifi;along:ends.vertical?26:20
                name:network?"Wi-Fi, "+network.name:"Wi-Fi, not connected"
                Sign {
                    anchors.centerIn:parent;color:parent.network?ends.look.ink:ends.look.muted
                    text:!parent.network?"\ue648":parent.strength<.34?"\ue4ca":parent.strength<.67?"\ue4d9":"\ue63e"
                }
            }
            Cell {
                id:sound
                readonly property int amount:Math.round((line.audio?.volume??0)*100)
                readonly property bool silent:!!line.audio?.muted||!amount
                visible:!!line.audio;along:ends.vertical?26:20
                name:silent?"Sound off":"Volume "+amount+"%"
                Sign {
                    anchors.centerIn:parent;color:sound.silent?ends.look.muted:ends.look.ink
                    text:ends.shell.speaker(sound.silent?0:sound.amount)
                }
                WheelHandler {
                    acceptedDevices:PointerDevice.Mouse|PointerDevice.TouchPad
                    // Proportional, so a touchpad moves smoothly and a wheel click is 5%.
                    onWheel:e=>{if(line.audio)line.audio.volume=Math.max(0,Math.min(1,line.audio.volume+e.angleDelta.y/2400))}
                }
            }
            Cell {
                id:power
                visible:!!line.battery?.isPresent
                along:ends.vertical?36:charged.width+7+cellShape.width
                name:"Battery "+Math.round(line.charge*100)+"%"+(line.plugged?", plugged in":"")
                // Always as wide as three digits; the free one falls into the gap before it.
                Item {
                    id:charged
                    width:Math.ceil(ends.digit*(ends.vertical?11/13:1))*3;height:digits.height
                    x:ends.vertical?(parent.width-width)/2:0
                    y:ends.vertical?parent.height-height:(parent.height-height)/2
                    Figures {
                        id:digits
                        x:ends.vertical?(parent.width-width)/2:parent.width-width
                        value:String(Math.round(line.charge*100));size:ends.vertical?11:13
                    }
                }
                Item {
                    id:cellShape
                    width:26;height:12
                    x:ends.vertical?(parent.width-width)/2:charged.width+7
                    y:ends.vertical?4:(parent.height-height)/2
                    Rectangle {
                        width:23;height:12;radius:4;color:"transparent";border.width:1;border.color:Qt.alpha(ends.look.ink,.5)
                        Rectangle {x:2;y:2;height:8;radius:2;width:Math.max(3,19*Math.min(1,line.charge));color:line.low||line.plugged?ends.look.accent:ends.look.ink}
                    }
                    Rectangle {x:24;y:4;width:2;height:4;radius:1;color:Qt.alpha(ends.look.ink,.5)}
                }
            }
            Word {
                visible:ends.clock&&ends.shell.t.island_clock==="date"
                text:Qt.formatDateTime(ends.now,ends.vertical?"ddd\nd":"ddd d MMM")
                height:ends.vertical?implicitHeight:ends.depth;width:ends.vertical?ends.depth:implicitWidth
                horizontalAlignment:Text.AlignHCenter;verticalAlignment:Text.AlignVCenter
                font.weight:500;font.pixelSize:ends.vertical?11:13;color:ends.look.muted
            }
            Cell {
                id:time
                visible:ends.clock
                along:ends.vertical?hours.height*2+2:hours.width
                name:Qt.formatDateTime(ends.now,"dddd d MMMM, HH:mm")
                Figures {
                    id:hours
                    size:ends.vertical?15:13
                    value:Qt.formatDateTime(ends.now,ends.vertical?"HH":"HH:mm")
                    x:ends.vertical?(parent.width-width)/2:0
                    y:ends.vertical?4:(parent.height-height)/2
                }
                Figures {
                    visible:ends.vertical
                    size:15;value:Qt.formatDateTime(ends.now,"mm")
                    x:(parent.width-width)/2;y:hours.y+hours.height-2
                }
            }
        }
    }
}
