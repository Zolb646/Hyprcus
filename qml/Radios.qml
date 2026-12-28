import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell

// A tile for Wi-Fi and one for Bluetooth. The symbol turns the radio on and off, the rest of the
// tile opens a list to choose from.
ColumnLayout {
    id: radios
    required property var shell
    // Colors of the tiles, and those of the page around them.
    required property var look
    required property var base
    readonly property var kinds: [wifi.item,blue.item].filter(k=>k?.present)
    readonly property bool present: kinds.length>0
    property var chosen: null
    readonly property bool listing: !!chosen
    // The row that shows its password field or its buttons.
    property var unfolded: null
    spacing: 8
    function choose(kind){
        if(chosen)chosen.open=false
        unfolded=null;place.rows=[];place.settled=false
        chosen=chosen===kind?null:kind
        // A list, and a password even more, has to stay when the pointer leaves the island.
        if(chosen){shell.byHover=false;chosen.open=true;settle.restart()}
    }
    onKindsChanged:if(chosen&&!kinds.includes(chosen))choose(chosen)
    onVisibleChanged:if(!visible&&chosen)choose(chosen)
    // Each one apart, so a Quickshell without one module still has the other.
    Loader {id:wifi;visible:false;source:"Wifi.qml"}
    Loader {id:blue;visible:false;source:"Blue.qml"}
    // Sorted while the first ones arrive. After that a row keeps its place, or it would move away
    // from under the pointer whenever a signal changes.
    QtObject {
        id:place
        property bool settled:false
        property var rows:[]
        function sort(){
            const here=[...(radios.chosen?.found??[])],kept=settled?rows.filter(o=>here.includes(o)):[]
            rows=[...kept,...here.filter(o=>!kept.includes(o)).sort(radios.chosen?.before)]
        }
    }
    Timer {id:settle;interval:900;onTriggered:place.settled=true}
    Connections {
        target:radios.chosen
        function onFoundChanged(){place.sort()}
        function onDone(item){if(radios.unfolded===item)radios.unfolded=null}
        function onFailed(item){if(radios.chosen.asks(item))radios.unfolded=item}
    }
    component Sign: Text {font.family:radios.look.symbols;font.pixelSize:20;color:radios.base.muted}
    component Word: Text {
        textFormat:Text.PlainText;elide:Text.ElideRight
        font.family:radios.look.family;font.pixelSize:14;color:radios.base.ink
    }
    GridLayout {
        // On a side edge the page is too narrow for two names next to each other.
        Layout.fillWidth:true;columns:radios.width<400?1:2;columnSpacing:10;rowSpacing:8
        Repeater {
            model:radios.kinds
            Rectangle {
                id:tile
                required property var modelData
                readonly property bool here:radios.chosen===modelData
                readonly property bool on:modelData.on
                readonly property color text:on?radios.look.onAccent:radios.look.ink
                visible:here||!radios.listing
                Layout.fillWidth:true;Layout.preferredWidth:1;implicitHeight:56
                radius:Math.min(18,radios.look.round)
                color:on?radios.look.accent:over.hovered?Qt.lighter(radios.look.raised,1.12):radios.look.raised
                Accessible.role:Accessible.Button
                Accessible.name:modelData.label+", choose"
                Accessible.onPressAction:radios.choose(modelData)
                HoverHandler {id:over;cursorShape:Qt.PointingHandCursor}
                TapHandler {onTapped:radios.choose(tile.modelData)}
                RowLayout {
                    anchors.fill:parent;anchors.leftMargin:8;anchors.rightMargin:12;spacing:8
                    Rectangle {
                        implicitWidth:40;implicitHeight:40;radius:Math.min(14,radios.look.round)
                        color:Qt.alpha(tile.text,flip.hovered?.2:.1)
                        Accessible.role:Accessible.CheckBox
                        Accessible.name:tile.modelData.name
                        Accessible.checked:tile.on
                        Accessible.onPressAction:tile.modelData.flip()
                        Sign {anchors.centerIn:parent;text:tile.modelData.glyph;font.pixelSize:22;color:tile.text}
                        HoverHandler {id:flip}
                        TapHandler {gesturePolicy:TapHandler.ReleaseWithinBounds;onTapped:tile.modelData.flip()}
                    }
                    Word {
                        Layout.fillWidth:true;text:tile.modelData.label;font.weight:600
                        color:tile.on?radios.look.strong??tile.text:tile.text
                    }
                    Sign {text:"\ue5cf";color:tile.text;rotation:tile.here?180:0}
                }
            }
        }
    }
    ListView {
        id:list
        visible:radios.listing&&count>0
        Layout.fillWidth:true;implicitHeight:Math.min(300,contentHeight)
        clip:true;spacing:2;boundsBehavior:Flickable.StopAtBounds
        // A half typed password must survive scrolling.
        cacheBuffer:4000
        ScrollBar.vertical:ScrollBar {policy:list.contentHeight>list.height?ScrollBar.AsNeeded:ScrollBar.AlwaysOff}
        model:ScriptModel {values:place.rows}
        delegate:Rectangle {
            id:row
            required property var modelData
            readonly property var radio:radios.chosen
            readonly property bool wide:!!modelData&&radios.unfolded===modelData
            readonly property string note:radio?.note(modelData)??""
            width:ListView.view.width;height:body.implicitHeight
            radius:Math.min(14,radios.look.round)
            color:wide||over.hovered?Qt.alpha(radios.base.ink,.09):"transparent"
            HoverHandler {id:over}
            ColumnLayout {
                id:body;width:parent.width;spacing:0
                Item {
                    Layout.fillWidth:true;implicitHeight:44
                    Accessible.role:Accessible.Button
                    Accessible.name:(row.radio?.title(row.modelData)??"")+(row.note?", "+row.note:"")
                    Accessible.onPressAction:tap.go()
                    HoverHandler {cursorShape:Qt.PointingHandCursor}
                    TapHandler {
                        id:tap
                        function go(){
                            if(row.wide)radios.unfolded=null
                            else radios.unfolded=row.radio.pick(row.modelData)?row.modelData:null
                        }
                        onTapped:go()
                    }
                    RowLayout {
                        anchors.fill:parent;anchors.leftMargin:12;anchors.rightMargin:12;spacing:10
                        Sign {text:row.radio?.sign(row.modelData)??"";color:row.radio?.active(row.modelData)?radios.base.accent:radios.base.muted}
                        Word {Layout.fillWidth:true;text:row.radio?.title(row.modelData)??"";font.weight:row.radio?.active(row.modelData)?600:400}
                        Word {text:row.note;color:radios.base.muted;font.pixelSize:12;Layout.maximumWidth:row.width*.55}
                        Sign {visible:!row.note&&!!row.radio?.locked(row.modelData);text:"\ue897";font.pixelSize:15}
                        Sign {
                            visible:!row.wide&&!!row.note&&over.hovered;text:"\ue5d3"
                            Accessible.role:Accessible.Button;Accessible.name:"More"
                            TapHandler {gesturePolicy:TapHandler.ReleaseWithinBounds;onTapped:radios.unfolded=row.modelData}
                        }
                    }
                }
                Word {
                    visible:row.wide&&!!text;text:row.radio?.hint(row.modelData)??""
                    Layout.fillWidth:true;Layout.margins:12;Layout.topMargin:0
                    wrapMode:Text.Wrap;elide:Text.ElideNone;font.pixelSize:12;color:radios.base.muted
                }
                RowLayout {
                    // Not entry.visible: that is false for as long as this row is hidden.
                    visible:row.wide&&(entry.wanted||acts.count>0)
                    Layout.fillWidth:true;Layout.margins:12;Layout.topMargin:0;spacing:8
                    TextField {
                        id:entry
                        readonly property bool wanted:row.wide&&!!row.radio?.asks(row.modelData)
                        readonly property bool enough:!!row.radio?.enough(row.modelData,text)
                        function send(){if(enough){row.radio.enter(row.modelData,text);radios.unfolded=null}}
                        visible:wanted
                        // A hidden field would keep the keyboard and send what is typed into it.
                        onWantedChanged:if(wanted)Qt.callLater(take);else {text="";focus=false}
                        function take(){if(wanted)forceActiveFocus()}
                        Layout.fillWidth:true;implicitHeight:36;leftPadding:14;rightPadding:38
                        echoMode:eye.shown?TextInput.Normal:TextInput.Password
                        inputMethodHints:Qt.ImhSensitiveData|Qt.ImhNoPredictiveText|Qt.ImhNoAutoUppercase
                        color:radios.base.ink;font.family:radios.look.family;font.pixelSize:14
                        placeholderText:"Password";placeholderTextColor:radios.base.muted
                        selectionColor:radios.base.accent;selectedTextColor:radios.base.onAccent
                        background:Rectangle {radius:Math.min(18,radios.look.round);color:Qt.alpha(radios.base.ink,.08);border.width:entry.activeFocus?1:0;border.color:radios.base.line}
                        onAccepted:send()
                        Keys.onEscapePressed:radios.unfolded=null
                        Sign {
                            id:eye
                            property bool shown:false
                            anchors.right:parent.right;anchors.rightMargin:12;anchors.verticalCenter:parent.verticalCenter
                            text:shown?"\ue8f5":"\ue8f4";font.pixelSize:18
                            Accessible.role:Accessible.CheckBox;Accessible.name:"Show the password"
                            HoverHandler {cursorShape:Qt.PointingHandCursor}
                            TapHandler {onTapped:eye.shown=!eye.shown}
                        }
                    }
                    Push {visible:entry.wanted;strong:true;enabled:entry.enough;label:"Connect";onPushed:entry.send()}
                    Repeater {
                        id:acts
                        model:row.wide?row.radio?.acts(row.modelData)??[]:[]
                        Push {
                            required property string modelData
                            strong:modelData==="Connect";label:modelData
                            // Folding the row removes this button, and with it every name used here.
                            onPushed:{const what=modelData,item=row.modelData,radio=row.radio;radios.unfolded=null;radio.act(item,what)}
                        }
                    }
                }
            }
        }
    }
    component Push: Rectangle {
        id:push
        required property string label
        property bool strong:false
        signal pushed()
        implicitWidth:word.implicitWidth+28;implicitHeight:36;radius:Math.min(18,radios.look.round)
        opacity:enabled?1:.45
        color:strong?radios.base.accent:Qt.alpha(radios.base.ink,hit.hovered?.18:.1)
        Accessible.role:Accessible.Button;Accessible.name:label
        Accessible.onPressAction:pushed()
        Word {id:word;anchors.centerIn:parent;text:push.label;font.pixelSize:13;font.weight:600;color:push.strong?radios.base.onAccent:radios.base.ink}
        HoverHandler {id:hit;cursorShape:Qt.PointingHandCursor}
        TapHandler {onTapped:push.pushed()}
    }
    Word {
        visible:radios.listing&&!list.count
        Layout.fillWidth:true;Layout.margins:12
        text:!radios.chosen?"":radios.chosen.on?radios.chosen.empty:radios.chosen.name+" is off"
        color:radios.base.muted;font.pixelSize:13
    }
}
