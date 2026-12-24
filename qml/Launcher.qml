import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Widgets

Rectangle {
    id: launcher
    required property var look
    property bool embedded: false
    readonly property color accent: look.accent
    required property bool compact
    signal dismiss()
    readonly property int columns: compact || width < 510 ? 1 : 5
    readonly property var favorites: ["com.t3tools.t3code","google-chrome","org.gnome.nautilus","foot","dev.zed.zed","discord","io.github.zolb646.hyprcus","steam","org.gnome.calculator","org.gnome.settings"]
    readonly property var results: {
        const term = query.text.trim().toLowerCase()
        const rank = app => {
            if (term) return app.name.toLowerCase().startsWith(term) ? 0 : 1
            const i = favorites.indexOf(app.id.toLowerCase().replace(/\.desktop$/,""))
            return i < 0 ? 100 : i
        }
        return DesktopEntries.applications.values.filter(app =>
            app.name && (!term || (app.name+" "+app.id+" "+(app.genericName||"")).toLowerCase().includes(term))
        ).sort((a,b)=>rank(a)-rank(b)||a.name.localeCompare(b.name))
    }
    function open() {
        query.clear()
        apps.currentIndex=0
        apps.positionViewAtBeginning()
        query.forceActiveFocus()
    }
    function choose(i) {
        const app=results[i]
        if(!app)return
        dismiss()
        const adapter=({"foot":"foot","kitty":"kitty","com.mitchellh.ghostty":"ghostty"})[app.id.toLowerCase().replace(/\.desktop$/,"")]
        if(adapter)Quickshell.execDetached([Quickshell.env("HC_BIN"),"launch",adapter])
        else app.execute()
    }
    radius:look.round
    color:embedded?"transparent":look.bg
    border.width:embedded?0:1
    border.color:look.line
    MouseArea {anchors.fill:parent;onClicked:query.forceActiveFocus()}
    ColumnLayout {
        anchors.fill:parent
        anchors.margins:20
        spacing:14
        RowLayout {
            Layout.fillWidth:true
            spacing:14
            Layout.leftMargin:8
            Layout.rightMargin:6
            Rectangle {
                width:17;height:17;radius:9;color:"transparent"
                border.width:2;border.color:launcher.accent
                Rectangle {x:13;y:16;width:8;height:2;radius:1;color:launcher.accent;rotation:45}
            }
            TextInput {
                id:query
                Layout.fillWidth:true
                Layout.preferredHeight:36
                font.pixelSize:19;color:launcher.look.ink;font.family:launcher.look.family;verticalAlignment:TextInput.AlignVCenter
                selectionColor:launcher.accent;selectedTextColor:launcher.look.onAccent;clip:true
                Text {
                    anchors.verticalCenter:parent.verticalCenter
                    visible:!query.text && !query.preeditText
                    text:"Search applications";color:launcher.look.muted;font:query.font
                }
                onTextChanged:{apps.currentIndex=0;apps.positionViewAtBeginning()}
                onAccepted:launcher.choose(apps.currentIndex)
                Keys.onPressed:event=>{
                    if(event.key===Qt.Key_Escape){launcher.dismiss();event.accepted=true;return}
                    const delta=({[Qt.Key_Up]:-launcher.columns,[Qt.Key_Down]:launcher.columns,[Qt.Key_Left]:-1,[Qt.Key_Right]:1,[Qt.Key_Tab]:1})[event.key]
                    if(delta===undefined)return
                    if(query.text && (event.key===Qt.Key_Left||event.key===Qt.Key_Right))return
                    apps.currentIndex=Math.max(0,Math.min(apps.count-1,apps.currentIndex+delta))
                    event.accepted=true
                }
            }
            Rectangle {
                visible:!launcher.embedded
                implicitWidth:44;implicitHeight:25;radius:7;color:launcher.look.wash
                Text {anchors.centerIn:parent;text:"Esc";font.family:launcher.look.family;color:launcher.look.muted;font.pixelSize:12}
                TapHandler {onTapped:launcher.dismiss()}
            }
        }
        Rectangle {visible:!launcher.embedded;Layout.fillWidth:true;height:1;color:launcher.look.line}
        GridView {
            id:apps
            Layout.fillWidth:true;Layout.fillHeight:true
            clip:true;boundsBehavior:Flickable.StopAtBounds
            model:launcher.results
            cellWidth:width/launcher.columns
            cellHeight:height/Math.max(1,Math.floor(height/(launcher.columns===1?52:98)))
            ScrollBar.vertical:ScrollBar {width:5;policy:ScrollBar.AsNeeded}
            Text {anchors.centerIn:parent;visible:!apps.count;text:"No matching applications";color:launcher.look.muted;font.family:launcher.look.family;font.pixelSize:16}
            delegate:Item {
                id:entry
                required property var modelData
                required property int index
                width:apps.cellWidth;height:apps.cellHeight
                readonly property bool row:launcher.columns===1
                readonly property bool cut:label.truncated
                readonly property bool selected:GridView.isCurrentItem
                Rectangle {
                    anchors.fill:parent;anchors.margins:3;radius:Math.min(15,launcher.look.round)
                    color:entry.selected?launcher.look.raised:over.hovered?launcher.look.wash:"transparent"
                    Behavior on color {ColorAnimation {duration:110}}
                    Image {
                        id:icon
                        width:entry.row?32:46;height:width
                        x:entry.row?12:(parent.width-width)/2;y:entry.row?(parent.height-height)/2:13
                        sourceSize:Qt.size(80,80)
                        fillMode:Image.PreserveAspectFit
                        source:entry.modelData.icon.startsWith("/")?"file://"+entry.modelData.icon:Quickshell.iconPath(entry.modelData.icon,true)
                        scale:over.hovered?1.08:1
                        Behavior on scale {NumberAnimation {duration:145;easing.type:Easing.OutCubic}}
                        Rectangle {
                            anchors.fill:parent;radius:12;visible:icon.status!==Image.Ready
                            color:launcher.look.raised
                            Text {anchors.centerIn:parent;text:entry.modelData.name.slice(0,1);font.pixelSize:20;color:launcher.accent}
                        }
                    }
                    Text {
                        id:label
                        text:entry.modelData.name;textFormat:Text.PlainText
                        color:entry.selected?launcher.accent:launcher.look.ink;font.family:launcher.look.family;font.pixelSize:entry.row?14:13
                        width:parent.width-(entry.row?72:10)
                        x:entry.row?58:5;y:entry.row?(parent.height-height)/2:70
                        elide:Text.ElideRight;horizontalAlignment:entry.row?Text.AlignLeft:Text.AlignHCenter
                    }
                }
                ToolTip.visible:!launcher.embedded && over.hovered && entry.modelData.name.length>15
                ToolTip.delay:450
                ToolTip.text:entry.modelData.name
                HoverHandler {
                    id:over;cursorShape:Qt.PointingHandCursor
                    onHoveredChanged:if(hovered)tip.entry=entry;else if(tip.entry===entry)tip.entry=null
                }
                TapHandler {onTapped:launcher.choose(entry.index)}
            }
        }
        RowLayout {
            visible:!launcher.embedded
            Layout.fillWidth:true;Layout.leftMargin:8;Layout.rightMargin:8
            Text {text:apps.count+" applications";font.family:launcher.look.family;font.pixelSize:12;color:launcher.look.muted}
            Item {Layout.fillWidth:true}
            Text {text:"↑ ↓   Navigate       ↵   Open";font.family:launcher.look.family;font.pixelSize:12;color:launcher.look.muted}
        }
    }
    // The island shows a cut name in its own colors instead of the toolkit's yellow box.
    ToolTip {
        id:tip
        property Item entry
        parent:entry??launcher;visible:launcher.embedded&&!!entry?.cut;delay:450;padding:8
        contentItem:Text {text:tip.entry?.modelData.name??"";textFormat:Text.PlainText;color:launcher.look.ink;font.family:launcher.look.family;font.pixelSize:12}
        background:Rectangle {radius:Math.min(9,launcher.look.round);color:launcher.look.raised;border.width:1;border.color:launcher.look.line}
    }
}
