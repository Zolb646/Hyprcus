import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell

FloatingWindow {
    id: win
    title: "Hyprcus Chrome"
    implicitWidth: 560
    implicitHeight: 420
    color: look.bg
    visible: true
    onClosed: Qt.quit()
    readonly property Look look: Look {theme:JSON.parse(Quickshell.env("HC_THEME")||"null")}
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
        color:win.look.ink;font.family:win.look.family;font.pixelSize:15;textFormat:Text.PlainText
        Layout.fillWidth:true;wrapMode:Text.Wrap
    }
    component Press: Item {
        id: press
        required property string label
        property string hint
        property bool primary:false
        signal clicked()
        activeFocusOnTab:true
        Accessible.role:Accessible.Button;Accessible.name:label
        Keys.onReturnPressed:clicked()
        Keys.onSpacePressed:clicked()
        Rectangle {
            anchors.fill:parent
            color:press.primary?(hover.hovered?Qt.tint(win.look.accent,Qt.alpha(win.look.ink,.18)):win.look.accent):hover.hovered?win.look.wash:"transparent"
        }
        Rectangle {anchors.fill:parent;visible:press.activeFocus;color:"transparent";border.width:2;border.color:press.primary?win.look.onAccent:win.look.accent}
        Text {
            x:28;anchors.verticalCenter:parent.verticalCenter;text:press.label
            font.family:win.look.family;font.pixelSize:press.primary?17:15;font.weight:press.primary?600:400
            color:press.primary?win.look.onAccent:win.look.ink
        }
        Text {
            anchors.right:parent.right;anchors.rightMargin:28;anchors.verticalCenter:parent.verticalCenter;text:press.hint
            font.family:win.look.family;font.pixelSize:13;color:press.primary?win.look.onAccent:win.look.muted
        }
        HoverHandler {id:hover;cursorShape:Qt.PointingHandCursor}
        TapHandler {onTapped:press.clicked()}
    }
    Row {
        id:strip;width:parent.width;height:48
        Repeater {
            model:win.look.palette
            Rectangle {required property string modelData;required property int index;width:strip.width*(index===0?2:1)/6;height:48;color:modelData}
        }
    }
    ColumnLayout {
        x:28;width:parent.width-56;anchors.top:strip.bottom;anchors.topMargin:22;spacing:10
        Line {text:"Chrome theme";font.pixelSize:24;font.weight:600}
        Line {text:"Your active theme's colors for tabs and the toolbar.";color:win.look.muted}
        Line {text:"1.  Turn on Developer mode and click Load unpacked.";Layout.topMargin:8}
        Line {text:"2.  Press Ctrl + L, then Ctrl + V. Confirm with Select Folder."}
        TextField {
            id:path;text:Quickshell.env("HC_FOLDER")+"/";readOnly:true;selectByMouse:true;leftPadding:0
            Layout.fillWidth:true;color:win.look.muted;font.family:win.look.family;font.pixelSize:13
            selectionColor:win.look.accent;selectedTextColor:win.look.onAccent
            background:Item {Rectangle {anchors.bottom:parent.bottom;width:parent.width;height:2;color:win.look.line}}
        }
        Line {text:win.status;font.pixelSize:13}
        Line {text:"After changing colors, load this folder again.";font.pixelSize:13;color:win.look.muted}
    }
    Press {
        visible:!!win.browser
        anchors.bottom:main.top;width:parent.width;height:44;label:"Copy path only";onClicked:win.copyPath()
    }
    Press {
        id:main
        anchors.bottom:parent.bottom;width:parent.width;height:56;primary:true;hint:"Ctrl Enter"
        label:win.browser?"Copy path and open Chrome":"Copy theme path";onClicked:win.connectBrowser()
    }
}
