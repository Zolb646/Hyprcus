import QtQuick

// The selected theme drawn at window size: its wallpaper and its notch, bar or rail.
Item {
    id: stage
    required property var look
    required property var theme
    required property date now
    property string bin
    property string file
    readonly property bool notch: theme.shell==="notch"
    readonly property bool upright: !notch&&["left","right"].includes(theme.edge)
    readonly property bool bone: upright&&theme.pattern==="ossuary"
    readonly property bool pill: !notch&&!upright&&theme.pattern==="stillwater"
    readonly property int thick: notch?30:upright?Math.max(bone?44:72,theme.height):Math.max(40,theme.height)+(bone?0:theme.margin)
    readonly property int leftInset: upright&&theme.edge==="left"?thick:0
    readonly property int rightInset: upright&&theme.edge==="right"?thick:0
    readonly property int topInset: notch||theme.edge==="top"?thick:0
    readonly property int bottomInset: !notch&&theme.edge==="bottom"?thick:0
    readonly property color sheet: Qt.alpha(look.bg,Math.max(.6,theme.alpha))
    component Label: Text {
        color:stage.look.ink;font.family:stage.look.family;font.pixelSize:13;font.weight:600;textFormat:Text.PlainText
    }
    component Marks: Grid {
        id:marks
        property bool numbers:stage.theme.indicator==="numbers"
        property bool column:false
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
                    color:mark.on?stage.look.accent:stage.look.muted
                }
                Label {
                    id:digit;visible:marks.numbers;text:stage.bone?String(mark.index+1).padStart(2,"0"):mark.index+1
                    color:mark.on?stage.look.accent:stage.look.muted
                }
            }
        }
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
    Rectangle {
        id:cap
        visible:stage.notch;anchors.horizontalCenter:parent.horizontalCenter
        width:2*Math.max(dots.width,cell.width)+clock.width+76;height:34
        color:stage.look.luminance(stage.look.bg)<.2?Qt.darker(stage.look.bg,1.55):stage.look.bg
        bottomLeftRadius:Math.min(16,stage.theme.radius);bottomRightRadius:bottomLeftRadius
        Marks {id:dots;numbers:false;x:20;anchors.verticalCenter:parent.verticalCenter}
        Label {id:clock;anchors.centerIn:parent;text:Qt.formatDateTime(stage.now,"HH:mm");font.pixelSize:14}
        Rectangle {
            id:cell;width:22;height:11;radius:3.5;color:stage.look.ink
            anchors.right:parent.right;anchors.rightMargin:20;anchors.verticalCenter:parent.verticalCenter
        }
    }
    Ear {visible:stage.notch;fill:cap.color;anchors.right:cap.left}
    Ear {visible:stage.notch;fill:cap.color;anchors.left:cap.right;flip:true}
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
                    font.family:stage.look.symbols;font.pixelSize:24;color:stage.look.ink
                }
            }
        }
    }
}
