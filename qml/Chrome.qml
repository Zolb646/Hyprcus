import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell

FloatingWindow {
    id: win
    title: "Hyprcus · Chrome"
    implicitWidth: 560
    implicitHeight: 410
    color: "#101217"
    visible: true
    onClosed: Qt.quit()
    readonly property string browser: Quickshell.env("HC_BROWSER") || ""
    property string status: "Keep this window open until you paste the folder path."
    function copyPath() {
        path.selectAll()
        path.copy()
        status = "Folder path copied. Paste it in Chrome’s folder picker."
    }
    function connectBrowser() {
        copyPath()
        if (browser) Quickshell.execDetached([browser,"chrome://extensions/"])
        else status = "Open chrome://extensions in Chrome. The folder path is copied."
    }
    Shortcut {sequence:"Escape";onActivated:Qt.quit()}
    Shortcut {sequence:"Ctrl+Return";onActivated:win.connectBrowser()}
    component Line: Text {
        color:"#e9edf5";font.pixelSize:14;textFormat:Text.PlainText
        Layout.fillWidth:true;wrapMode:Text.Wrap
    }
    component Option: Rectangle {
        id: option
        required property string label
        property bool primary:false
        signal clicked()
        implicitWidth:caption.width+32;implicitHeight:44;radius:12
        color:primary?(hover.hovered?"#c6fff3":"#92e2d4"):(hover.hovered?"#343944":"#242832")
        Text {id:caption;anchors.centerIn:parent;text:option.label;font.pixelSize:14;font.weight:600;color:option.primary?"#102522":"white"}
        HoverHandler {id:hover;cursorShape:Qt.PointingHandCursor}
        TapHandler {onTapped:option.clicked()}
    }
    ColumnLayout {
        anchors.centerIn:parent;width:Math.min(510,parent.width-36);spacing:14
        Line {text:"Chrome theme";font.pixelSize:27;font.weight:650}
        Line {text:"Use your active Hyprcus colors for tabs and the toolbar.";color:"#b5bfce"}
        RowLayout {
            Option {label:win.browser?"Copy path & open Chrome":"Copy theme path";primary:true;onClicked:win.connectBrowser()}
            Option {visible:!!win.browser;label:"Copy path";onClicked:win.copyPath()}
        }
        Line {text:win.status;color:"#92e2d4";font.pixelSize:13}
        Line {text:"1.   Turn on Developer mode and click Load unpacked."}
        Line {text:"2.   Press Ctrl + L, then Ctrl + V. Confirm with Select Folder."}
        TextField {
            id:path;text:Quickshell.env("HC_FOLDER")+"/";readOnly:true;selectByMouse:true
            Layout.fillWidth:true;color:"#ccd3df";font.pixelSize:13
            background:Rectangle {color:"#1c2029";radius:8}
        }
        Line {text:"After changing colors, load this folder again to refresh Chrome.";font.pixelSize:13;color:"#a8b2c3"}
    }
}
