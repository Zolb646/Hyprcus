import QtQuick
import QtQuick.Layouts
import Quickshell.Io

Rectangle {
    id: inbox
    required property var shell
    property bool embedded:false
    property var look:shell.look
    width:embedded?parent.width:Math.min(396,parent.width-24)
    height:embedded?parent.height:parent.height-28
    y:embedded?0:14
    x:embedded?0:parent.width-width-14
    color:embedded?"transparent":look.bg
    radius:look.round
    border.width:embedded?0:1
    border.color:look.line
    readonly property real wanted:list.count?22+list.contentHeight:120
    property var notices:[]
    property string message:"No recent notifications"
    onVisibleChanged:refresh()
    Component.onCompleted:if(embedded)refresh()
    function refresh(){
        notices=[]
        if(visible){message="No recent notifications";history.running=true;forceActiveFocus()}
    }
    Keys.onEscapePressed:shell.panel=""
    Process {
        id:history
        command:["busctl","--user","--json=short","call","org.freedesktop.Notifications","/fr/emersion/Mako","fr.emersion.Mako","ListHistory"]
        stdout:StdioCollector {onStreamFinished:{
            if(!text||!inbox.visible)return
            try{inbox.notices=JSON.parse(text).data[0]}catch(e){inbox.message="History unavailable"}
        }}
        onExited:code=>{if(code!==0)inbox.message="Notification history requires Mako"}
    }
    MouseArea {anchors.fill:parent}
    component Note:Text {
        textFormat:Text.PlainText;elide:Text.ElideRight
        font.family:inbox.look.family;font.pixelSize:14;color:inbox.look.ink;Layout.fillWidth:true
    }
    ColumnLayout {
        anchors.fill:parent;anchors.margins:inbox.embedded?20:22;anchors.topMargin:inbox.embedded?0:22;spacing:16
        RowLayout {
            // The tab above already names the page.
            visible:!inbox.embedded
            Note {text:"Notifications";font.pixelSize:21;font.weight:600}
            Note {text:"×";font.pixelSize:24;Layout.fillWidth:false
                TapHandler {onTapped:inbox.shell.panel=""}}
        }
        ListView {
            id:list
            Layout.fillWidth:true;Layout.fillHeight:true;spacing:10;clip:true
            // Older entries fade into the island instead of being cut in the middle of a line.
            Rectangle {
                parent:list;z:1;visible:inbox.embedded&&!list.atYEnd
                anchors.bottom:parent.bottom;width:parent.width;height:56
                gradient:Gradient {
                    GradientStop {position:0;color:Qt.alpha(inbox.look.bg,0)}
                    GradientStop {position:1;color:Qt.alpha(inbox.look.bg,inbox.shell.t.surface==="black"?1:.6)}
                }
            }
            model:inbox.notices
            Note {
                visible:!parent.count;text:inbox.message;opacity:.72
                width:inbox.embedded?parent.width:implicitWidth;height:inbox.embedded?parent.height:implicitHeight
                horizontalAlignment:inbox.embedded?Text.AlignHCenter:Text.AlignLeft;verticalAlignment:Text.AlignVCenter
            }
            delegate:Rectangle {
                required property var modelData
                width:ListView.view.width;height:body.implicitHeight+30
                radius:Math.min(13,inbox.look.round);color:inbox.embedded?Qt.alpha(inbox.look.ink,.09):inbox.look.raised
                ColumnLayout {
                    id:body;x:15;y:15;width:parent.width-30
                    Note {text:modelData["app-name"]?.data??"";color:inbox.look.accent;font.pixelSize:12}
                    Note {text:modelData.summary?.data??"";font.weight:600}
                    Note {text:modelData.body?.data??"";visible:!!text;wrapMode:Text.Wrap;maximumLineCount:4;opacity:.8}
                }
            }
        }
    }
}
