import QtQuick
import Quickshell.Services.UPower

// The selected theme drawn at window size: its wallpaper and its notch, bar or rail.
Item {
    id: stage
    required property var look
    required property var theme
    required property date now
    property string bin
    property string file
    readonly property bool notch: theme.shell==="notch"
    readonly property bool side: ["left","right"].includes(theme.edge)
    readonly property bool upright: !notch&&side
    readonly property bool bone: upright&&theme.pattern==="ossuary"
    readonly property bool pill: !notch&&!upright&&theme.pattern==="stillwater"
    readonly property int thick: notch?(side?46:34):upright?Math.max(bone?44:72,theme.height):Math.max(40,theme.height)+(bone?0:theme.margin)
    readonly property int leftInset: theme.edge==="left"?thick:0
    readonly property int rightInset: theme.edge==="right"?thick:0
    readonly property int topInset: theme.edge==="top"?thick:0
    readonly property int bottomInset: theme.edge==="bottom"?thick:0
    readonly property color sheet: Qt.alpha(look.bg,Math.max(.6,theme.alpha))
    component Label: Text {
        color:stage.look.ink;font.family:stage.look.family;font.pixelSize:13;font.weight:600;textFormat:Text.PlainText
    }
    component Marks: Grid {
        id:marks
        property bool numbers:!stage.notch&&stage.theme.indicator==="numbers"
        property bool column:false
        property var look:stage.look
        columns:column?1:99;spacing:numbers?(column?16:14):7
        horizontalItemAlignment:Grid.AlignHCenter;verticalItemAlignment:Grid.AlignVCenter
        Repeater {
            model:stage.theme.workspace_count
            Item {
                id:mark
                required property int index
                readonly property bool on:index===0
                implicitWidth:marks.numbers?digit.implicitWidth:marks.column?6:on?18:6
                implicitHeight:marks.numbers?digit.implicitHeight:marks.column&&on?18:6
                Rectangle {
                    visible:!marks.numbers;anchors.fill:parent;radius:3
                    color:mark.on?marks.look.accent:marks.look.muted
                }
                Label {
                    id:digit;visible:marks.numbers;text:stage.bone?String(mark.index+1).padStart(2,"0"):mark.index+1
                    color:mark.on?marks.look.accent:marks.look.muted
                }
            }
        }
    }
    // Solid without blur, like the real island.
    readonly property real cover: theme.surface==="black"||!(theme.blur>0)?1:theme.surface==="clear"?.62:.8
    component Lump: Rectangle {
        id:lump
        color:skin.look.bg
        bottomLeftRadius:stage.theme.radius<4?4:16;bottomRightRadius:bottomLeftRadius
        Ear {fill:lump.color;anchors.right:lump.left}
        Ear {fill:lump.color;anchors.left:lump.right;transform:Scale {origin.x:7;xScale:-1}}
    }
    Rectangle {anchors.fill:parent;color:stage.look.bg}
    Photo {
        id:photo
        anchors.fill:parent;bin:stage.bin;file:stage.file
        sourceSize.width:1920;horizontalAlignment:Image.AlignRight
        onStatusChanged:if(status===Image.Ready)appear.restart()
        NumberAnimation {id:appear;target:photo;property:"opacity";from:.2;to:1;duration:260;easing.type:Easing.OutCubic}
    }
    Label {
        visible:photo.status===Image.Error;anchors.centerIn:parent
        text:"This wallpaper could not be opened.";font.pixelSize:16
    }
    // Drawn along the top edge and turned to the chosen one, so every edge gets the same outline.
    Item {
        id:skin
        readonly property Look look: Look {theme:stage.look.island(stage.theme)}
        // Turning to the bottom or the left also swaps the two ends.
        readonly property bool swapped:["bottom","left"].includes(stage.theme.edge)
        visible:stage.notch&&!stage.side;opacity:stage.cover;layer.enabled:stage.cover<1;anchors.centerIn:parent
        width:stage.side?parent.height:parent.width;height:stage.side?parent.width:parent.height
        // Where a width or height sits centered on the strip, across the edge.
        function middle(size,room) {
            const gap=(stage.thick-size)/2
            return ["right","bottom"].includes(stage.theme.edge)?room-size-gap:gap
        }
        rotation:({right:90,bottom:180,left:270})[stage.theme.edge]??0
        Lump {anchors.horizontalCenter:parent.horizontalCenter;width:stage.side?108:120;height:stage.side?44:32}
        Lump {width:stage.side?first.height+28:first.width+32;height:stage.thick;x:skin.swapped?parent.width-width:0}
        Lump {width:stage.side?last.height+28:last.width+32;height:stage.thick;x:skin.swapped?0:parent.width-width}
    }
    // A side edge is one rail with the pages in its middle.
    Rectangle {
        visible:stage.notch&&stage.side
        width:stage.thick;height:parent.height;x:stage.theme.edge==="right"?parent.width-width:0
        color:Qt.alpha(skin.look.bg,stage.cover)
        Rectangle {
            visible:stage.cover<1;width:1;height:parent.height;x:stage.theme.edge==="right"?0:parent.width-1
            color:Qt.alpha(skin.look.ink,.3)
        }
        Column {
            anchors.centerIn:parent;spacing:20
            Repeater {
                model:(stage.theme.tabs??[]).filter(k=>k!=="media")
                Label {
                    required property string modelData
                    text:({controls:"\ue429",today:"\ue878",apps:"\ue5c3",themes:"\ue40a",walls:"\ue3f4",notifications:"\ue7f4"})[modelData]??""
                    font.family:skin.look.symbols;font.pixelSize:20;font.weight:400;color:skin.look.muted
                }
            }
        }
    }
    Grid {
        id:first
        visible:stage.notch;columns:stage.side?1:9;spacing:14
        horizontalItemAlignment:Grid.AlignHCenter;verticalItemAlignment:Grid.AlignVCenter
        x:stage.side?skin.middle(width,stage.width):16
        y:stage.side?14:skin.middle(height,stage.height)
        Marks {column:stage.side;look:skin.look}
    }
    Grid {
        id:last
        visible:stage.notch;columns:stage.side?1:9;spacing:12
        horizontalItemAlignment:Grid.AlignHCenter;verticalItemAlignment:Grid.AlignVCenter
        x:stage.side?skin.middle(width,stage.width):parent.width-width-16
        y:stage.side?parent.height-height-14:skin.middle(height,stage.height)
        Repeater {
            model:["\ue63e","\ue050"]
            Label {required property string modelData;text:modelData;font.family:skin.look.symbols;font.pixelSize:18;font.weight:400;color:skin.look.ink}
        }
        Grid {
            visible:!!UPower.displayDevice?.isPresent;columns:stage.side?1:2;spacing:stage.side?3:7
            layoutDirection:stage.side?Qt.LeftToRight:Qt.RightToLeft
            horizontalItemAlignment:Grid.AlignHCenter;verticalItemAlignment:Grid.AlignVCenter
            Item {
                width:26;height:12
                Rectangle {
                    width:23;height:12;radius:4;color:"transparent";border.width:1;border.color:Qt.alpha(skin.look.ink,.5)
                    Rectangle {x:2;y:2;height:8;radius:2;width:15;color:skin.look.ink}
                }
                Rectangle {x:24;y:4;width:2;height:4;radius:1;color:Qt.alpha(skin.look.ink,.5)}
            }
            Label {text:"80";font.pixelSize:stage.side?11:13;color:skin.look.ink}
        }
        Label {visible:stage.side;text:Qt.formatDateTime(stage.now,"HH\nmm");color:skin.look.ink}
    }
    Label {
        visible:stage.notch&&!stage.side;anchors.horizontalCenter:parent.horizontalCenter
        y:skin.middle(height,stage.height);text:Qt.formatDateTime(stage.now,"HH:mm");font.pixelSize:14;color:skin.look.ink
    }
    Rectangle {
        visible:!stage.notch&&!stage.upright
        readonly property int inset:stage.pill?0:stage.theme.margin
        width:stage.pill?strip.width+44:parent.width-2*inset
        height:stage.pill?42:Math.max(34,stage.theme.height)
        x:(parent.width-width)/2
        y:stage.theme.edge==="bottom"?parent.height-height-stage.theme.margin:stage.theme.margin
        radius:stage.pill?21:Math.min(height/2,stage.theme.radius)
        color:stage.sheet
        Row {
            id:strip;visible:stage.pill;anchors.centerIn:parent;spacing:26
            Marks {anchors.verticalCenter:parent.verticalCenter}
            Label {text:Qt.formatDateTime(stage.now,"ddd, d MMM    HH:mm");font.pixelSize:14}
        }
        Marks {visible:!stage.pill;anchors.verticalCenter:parent.verticalCenter;x:18}
        Label {visible:!stage.pill;anchors.centerIn:parent;text:Qt.formatDateTime(stage.now,"ddd, d MMM")}
        Label {visible:!stage.pill;anchors.verticalCenter:parent.verticalCenter;anchors.right:parent.right;anchors.rightMargin:18;text:Qt.formatDateTime(stage.now,"HH:mm")}
    }
    Rectangle {
        visible:stage.upright
        readonly property int inset:stage.bone?0:stage.theme.margin
        width:stage.thick-inset;height:parent.height-2*inset;y:inset
        x:stage.theme.edge==="right"?parent.width-width-inset:inset
        radius:stage.bone?0:Math.min(width/2,stage.theme.radius)
        color:stage.sheet
        Marks {column:true;numbers:stage.bone||stage.theme.indicator==="numbers";anchors.horizontalCenter:parent.horizontalCenter;y:28}
        Label {
            anchors.horizontalCenter:parent.horizontalCenter;anchors.bottom:parent.bottom;anchors.bottomMargin:20
            text:Qt.formatDateTime(stage.now,"HH\nmm");font.pixelSize:15
        }
    }
    Rectangle {
        visible:stage.theme.dock!=="off"
        readonly property bool flat:stage.theme.dock==="bottom"
        width:pins.width+20;height:pins.height+20;radius:Math.min(20,stage.theme.radius);color:stage.sheet
        x:flat?(parent.width-width)/2:stage.theme.dock==="left"?stage.leftInset+8:parent.width-width-stage.rightInset-8
        y:flat?parent.height-height-stage.bottomInset-8:(parent.height-height)/2
        Grid {
            id:pins;anchors.centerIn:parent;columns:parent.flat?99:1;spacing:14
            Repeater {
                model:stage.theme.pins
                Text {
                    required property string modelData
                    text:({apps:"\ue5c3",terminal:"\ueb8e",files:"\ue2c7",media:"\ue405",settings:"\ue8b8",appearance:"\ue40a"})[modelData]??"\ue5c3"
                    font.family:stage.look.symbols;font.pixelSize:Math.round(24*stage.theme.dock_size/38);color:stage.look.ink
                }
            }
        }
    }
}
