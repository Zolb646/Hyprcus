import QtQuick
import QtQuick.Controls

// The month, a timer and a short list of tasks.
Item {
    id: today
    required property var shell
    required property var look
    required property date now
    property bool upright: false
    readonly property var day: shell.day
    readonly property int gap: 26
    readonly property real side: upright?width:(width-gap)/2
    implicitHeight: upright?work.height+18+month.height:month.height
    function open() {month.shift=0;entry.forceActiveFocus()}

    component Word: Text {
        color:today.look.ink;font.family:today.look.family;font.pixelSize:14
        textFormat:Text.PlainText;elide:Text.ElideRight
    }
    component Key: Rectangle {
        id:key
        required property string glyph
        property real size:30
        signal pressed()
        width:size;height:size;radius:size/2
        Accessible.role:Accessible.Button
        color:over.hovered?today.look.wash:"transparent"
        Text {anchors.centerIn:parent;text:key.glyph;font.family:today.look.symbols;font.pixelSize:key.size*.66;color:over.hovered?today.look.ink:today.look.muted}
        HoverHandler {id:over;cursorShape:Qt.PointingHandCursor}
        TapHandler {onTapped:key.pressed()}
    }
    Item {
        id:month
        property int shift:0
        readonly property date first:new Date(today.now.getFullYear(),today.now.getMonth()+shift,1)
        readonly property int start:Qt.locale().firstDayOfWeek
        readonly property int lead:(first.getDay()-start+7)%7
        readonly property real cell:width/7
        x:today.upright?0:today.width-width;y:today.upright?work.height+18:0
        width:today.side;height:234
        WheelHandler {onWheel:e=>month.shift+=e.angleDelta.y>0?-1:1}
        Word {
            x:8;height:30;verticalAlignment:Text.AlignVCenter;font.weight:600
            text:Qt.formatDate(month.first,"MMMM yyyy")
            TapHandler {onTapped:month.shift=0}
        }
        Row {
            anchors.right:parent.right
            Key {glyph:"\ue5cb";Accessible.name:"Previous month";onPressed:month.shift--}
            Key {glyph:"\ue5cc";Accessible.name:"Next month";onPressed:month.shift++}
        }
        Repeater {
            model:7
            Word {
                required property int index
                x:index*month.cell;y:32;width:month.cell;height:22
                horizontalAlignment:Text.AlignHCenter;verticalAlignment:Text.AlignVCenter
                text:Qt.locale().dayName((month.start+index)%7,Locale.ShortFormat).slice(0,2)
                font.pixelSize:12;color:today.look.muted
            }
        }
        Repeater {
            model:42
            Item {
                id:cell
                required property int index
                readonly property date date:new Date(month.first.getFullYear(),month.first.getMonth(),1-month.lead+index)
                readonly property bool here:date.toDateString()===today.now.toDateString()
                x:index%7*month.cell;y:54+Math.floor(index/7)*30;width:month.cell;height:30
                Rectangle {anchors.centerIn:parent;visible:cell.here;width:27;height:27;radius:Math.min(13.5,today.look.round);color:today.look.accent}
                Word {
                    anchors.centerIn:parent;text:cell.date.getDate();font.pixelSize:13
                    font.weight:cell.here?700:500
                    color:cell.here?today.look.onAccent:today.look.ink
                    opacity:cell.date.getMonth()===month.first.getMonth()?1:.32
                }
            }
        }
    }
    Item {
        id:work
        width:today.side;height:today.upright?218:month.height
        Item {
            id:timer
            width:parent.width;height:40
            Row {
                visible:!today.day.timing;spacing:6;anchors.verticalCenter:parent.verticalCenter
                Text {
                    anchors.verticalCenter:parent.verticalCenter;text:"\ue425";rightPadding:4
                    font.family:today.look.symbols;font.pixelSize:20;color:today.look.muted
                }
                Repeater {
                    model:[5,15,25,50]
                    Rectangle {
                        id:preset
                        required property int modelData
                        width:46;height:32;radius:Math.min(16,today.look.round);color:over.hovered?Qt.alpha(today.look.ink,.18):today.look.wash
                        Accessible.role:Accessible.Button
                        Accessible.name:modelData+" minute timer"
                        Word {anchors.centerIn:parent;text:preset.modelData+"m";font.pixelSize:13;font.weight:600}
                        HoverHandler {id:over;cursorShape:Qt.PointingHandCursor}
                        TapHandler {onTapped:today.day.begin(preset.modelData)}
                    }
                }
            }
            Word {
                visible:today.day.timing;anchors.verticalCenter:parent.verticalCenter;x:4
                text:today.day.clock;font.pixelSize:28;font.weight:600;font.features:({tnum:1})
                color:today.day.ticking?today.look.ink:today.look.muted
            }
            Row {
                visible:today.day.timing;anchors.right:parent.right;anchors.verticalCenter:parent.verticalCenter
                Key {size:36;glyph:today.day.ticking?"\ue034":"\ue037";Accessible.name:"Pause or resume timer";onPressed:today.day.hold()}
                Key {size:36;glyph:"\ue5cd";Accessible.name:"Stop timer";onPressed:today.day.drop()}
            }
            Rectangle {
                visible:today.day.timing;anchors.bottom:parent.bottom;anchors.bottomMargin:-4
                width:parent.width;height:3;radius:1.5;color:today.look.line
                Rectangle {height:3;radius:1.5;color:today.look.accent;width:parent.width*Math.min(1,today.day.left/Math.max(1,today.day.span))}
            }
        }
        TextField {
            id:entry
            y:54;width:parent.width;height:36;leftPadding:14;rightPadding:14
            color:today.look.ink;font.family:today.look.family;font.pixelSize:14
            placeholderText:"Add a task";placeholderTextColor:today.look.muted
            selectionColor:today.look.accent;selectedTextColor:today.look.onAccent
            background:Rectangle {radius:Math.min(18,today.look.round);color:today.look.wash;border.width:entry.activeFocus?1:0;border.color:today.look.line}
            // An island opened by hovering has no keyboard yet.
            onPressed:if(today.shell.byHover)today.shell.show("today")
            onAccepted:{today.day.add(text);text=""}
            Keys.onEscapePressed:today.shell.panel=""
        }
        ListView {
            id:list
            y:98;width:parent.width;height:parent.height-y;clip:true
            boundsBehavior:Flickable.StopAtBounds
            model:today.day.tasks
            Word {visible:!list.count;x:14;y:10;text:"Nothing to do";color:today.look.muted;font.pixelSize:13}
            delegate:Item {
                id:task
                required property var modelData
                required property int index
                width:ListView.view.width;height:34
                HoverHandler {id:near}
                Rectangle {
                    x:12;anchors.verticalCenter:parent.verticalCenter;width:18;height:18;radius:Math.min(9,today.look.round)
                    color:task.modelData.done?today.look.accent:"transparent"
                    border.width:task.modelData.done?0:1.5;border.color:today.look.muted
                    Text {anchors.centerIn:parent;visible:task.modelData.done;text:"\ue5ca";font.family:today.look.symbols;font.pixelSize:14;color:today.look.onAccent}
                }
                Word {
                    x:40;width:parent.width-x-32;height:parent.height;verticalAlignment:Text.AlignVCenter
                    text:task.modelData.text;font.strikeout:task.modelData.done
                    color:task.modelData.done?today.look.muted:today.look.ink
                }
                MouseArea {anchors.fill:parent;cursorShape:Qt.PointingHandCursor;onClicked:today.day.toggle(task.index)}
                Key {
                    visible:near.hovered;anchors.right:parent.right;anchors.verticalCenter:parent.verticalCenter
                    glyph:"\ue5cd";size:28;Accessible.name:"Remove task";onPressed:today.day.remove(task.index)
                }
            }
        }
    }
}
