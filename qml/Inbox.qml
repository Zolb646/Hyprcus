import QtQuick
import QtQuick.Layouts
import Quickshell.Io

Rectangle {
    id: inbox
    required property var shell
    width:Math.min(396,parent.width-24)
    height:parent.height-28
    y:14
    x:parent.width-width-14
    color:shell.bg
    radius:20
    border.color:Qt.alpha(shell.fg,.15)
    property var notices:[]
    property string message:"No recent notifications"
    onVisibleChanged:{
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
        font.pixelSize:14;color:inbox.shell.fg;Layout.fillWidth:true
    }
    ColumnLayout {
        anchors.fill:parent;anchors.margins:22;spacing:16
        RowLayout {
            Note {text:"Notifications";font.pixelSize:21;font.weight:600}
            Note {text:"×";font.pixelSize:24;Layout.fillWidth:false
                TapHandler {onTapped:inbox.shell.panel=""}}
        }
        ListView {
            Layout.fillWidth:true;Layout.fillHeight:true;spacing:10;clip:true
            model:inbox.notices
            Note {visible:!parent.count;text:inbox.message;opacity:.72}
            delegate:Rectangle {
                required property var modelData
                width:ListView.view.width;height:body.implicitHeight+30
                radius:13;color:inbox.shell.t.palette[1]
                ColumnLayout {
                    id:body;x:15;y:15;width:parent.width-30
                    Note {text:modelData["app-name"]?.data??"";color:inbox.shell.accent;font.pixelSize:12}
                    Note {text:modelData.summary?.data??"";font.weight:600}
                    Note {text:modelData.body?.data??"";visible:!!text;wrapMode:Text.Wrap;maximumLineCount:4;opacity:.8}
                }
            }
        }
    }
}
