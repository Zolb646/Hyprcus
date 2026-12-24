import QtQuick
import QtQuick.Effects
import QtQuick.Layouts

// Everything the open island shows: a tab row and the page under it.
Item {
    id: deck
    required property var shell
    required property var home
    required property date now
    property bool live: false
    // Kept while the island closes, so the page does not change under the fade.
    property string page: "controls"
    readonly property bool picking: ["themes","walls","overview"].includes(page)
    readonly property string sheet: picking?"pick":page
    readonly property var look: picking&&pick.item?pick.item.look:home
    readonly property var player: shell.player
    readonly property int head: 66
    readonly property real tallest: Math.min(560,Screen.height-80)
    // One width for every tabbed page, so the tabs stay put while the pages change.
    readonly property var sizes: ({
        controls:[640,head+controls.implicitHeight+22],
        media:[640,head+media.implicitHeight+24],
        apps:[640,Math.min(470,tallest)],
        notifications:[640,Math.min(tallest,head+(inbox.item?.wanted??110))],
        pick:pick.item?[pick.item.wanted[0],head-20+pick.item.wanted[1]]:[640,330]
    })
    readonly property var wanted: [Math.min(sizes[sheet][0],Screen.width-16),Math.min(sizes[sheet][1],Screen.height-16)]
    // Kept once opened: the application list is slow to build.
    property bool appsUsed: false
    function sync() {
        if(!shell.panel)return
        page=["media","apps","notifications","themes","walls","overview"].includes(shell.panel)?shell.panel:"controls"
        if(page==="apps")appsUsed=true
    }
    function open() {
        sync()
        if(page==="apps")apps.item?.open()
        else if(picking)pick.item?.open()
        else if(page==="notifications"&&inbox.item)inbox.item.forceActiveFocus()
        else forceActiveFocus()
    }
    function browse(event) {if(picking)pick.item?.browse(event)}
    Component.onCompleted:sync()
    Connections {target:deck.shell;function onPanelChanged(){deck.sync()}}
    Keys.onEscapePressed:shell.panel=""

    component Word: Text {
        color:deck.look.ink;font.family:deck.home.family;font.pixelSize:14;font.weight:600
        textFormat:Text.PlainText;elide:Text.ElideRight
    }
    // Laid out at its final size and held to the screen edge, so nothing reflows while the island moves.
    component Sheet: Item {
        id:sheet
        required property string name
        readonly property bool shown:deck.sheet===name
        readonly property string edge:deck.shell.edge
        width:Math.min(deck.sizes[name][0],Screen.width-16);height:Math.min(deck.sizes[name][1],Screen.height-16)
        x:edge==="left"?0:edge==="right"?deck.width-width:(deck.width-width)/2
        y:edge==="bottom"?deck.height-height:0
        opacity:shown?1:0
        visible:opacity>0
        enabled:shown&&deck.live
        layer.enabled:opacity>0&&opacity<1
        layer.effect:MultiEffect {blurEnabled:true;blurMax:20;blur:1-sheet.opacity}
        Behavior on opacity {
            id:fade
            SequentialAnimation {
                PauseAnimation {duration:fade.targetValue?deck.home.pace*.12:0}
                NumberAnimation {duration:deck.home.pace*(fade.targetValue?.5:.25);easing.type:Easing.OutCubic}
            }
        }
    }
    Sheet {
        name:"controls"
        Controls {
            id:controls
            x:20;y:deck.head;width:parent.width-40
            shell:deck.shell;look:deck.home;wide:true
        }
    }
    Sheet {
        name:"media"
        Player {
            id:media
            x:22;y:deck.head;width:parent.width-44
            shell:deck.shell;look:deck.home;wide:true;live:deck.live&&deck.page==="media"
        }
    }
    Sheet {
        name:"apps"
        Loader {
            id:apps
            anchors.fill:parent;anchors.topMargin:deck.head-20;active:deck.appsUsed
            sourceComponent:Launcher {
                look:deck.home;embedded:true;compact:deck.shell.t.launcher==="list"
                onDismiss:deck.shell.panel=""
            }
        }
    }
    Sheet {
        name:"notifications"
        Loader {
            id:inbox
            anchors.fill:parent;anchors.topMargin:deck.head
            active:deck.live&&deck.page==="notifications"||parent.visible
            sourceComponent:Inbox {shell:deck.shell;look:deck.home;embedded:true}
        }
    }
    Sheet {
        name:"pick"
        // A pointer resting at the top edge lies on the tab row; the picker still has to work from there.
        MouseArea {
            width:parent.width;height:deck.head-20;acceptedButtons:Qt.LeftButton|Qt.RightButton
            onWheel:e=>pick.item?.browse(e)
            onClicked:e=>{
                if(e.button===Qt.RightButton)pick.item?.swap()
                else if(pick.item?.resting)pick.item.apply()
            }
        }
        Loader {
            id:pick
            anchors.fill:parent;anchors.topMargin:deck.head-20;active:deck.live&&deck.picking||parent.visible
            sourceComponent:Switcher {shell:deck.shell;home:deck.home;embedded:true}
        }
    }
    RowLayout {
        id:tabs
        readonly property var page:({controls:controls,media:media,apps:apps,notifications:inbox,pick:pick})[deck.sheet].parent
        x:page.x+18;y:page.y+16;width:page.width-40;height:34;spacing:2
        enabled:deck.live
        Repeater {
            model:[["controls","\ue429","Controls"],["media","\ue405","Now playing"],["apps","\ue5c3","Apps"],["themes","\ue40a","Themes"],["walls","\ue3f4","Wallpapers"],["notifications","\ue7f4","Notifications"]]
            Rectangle {
                id:tab
                required property var modelData
                readonly property bool here:(deck.page==="overview"?"themes":deck.page)===modelData[0]
                visible:modelData[0]!=="media"||!!deck.player
                implicitWidth:here?label.x+label.implicitWidth+15:40;implicitHeight:34;radius:Math.min(17,deck.home.round+5)
                clip:true
                color:here?deck.look.raised:over.hovered?deck.look.wash:"transparent"
                Accessible.role:Accessible.PageTab
                Accessible.name:modelData[2]
                Behavior on implicitWidth {NumberAnimation {duration:deck.home.pace*.6;easing.type:Easing.OutCubic}}
                Text {
                    x:10;anchors.verticalCenter:parent.verticalCenter;text:tab.modelData[1]
                    font.family:deck.home.symbols;font.pixelSize:20
                    color:tab.here||over.hovered?deck.look.ink:deck.look.muted
                }
                Word {id:label;x:37;anchors.verticalCenter:parent.verticalCenter;visible:tab.here;text:tab.modelData[2];font.pixelSize:13}
                HoverHandler {id:over;cursorShape:Qt.PointingHandCursor}
                // After scrolling with the pointer on a tab, a click means the selected picture.
                TapHandler {onTapped:if(deck.picking&&pick.item?.browsed)pick.item.apply();else deck.shell.show(tab.modelData[0])}
            }
        }
        // Gives way first when a wide font needs the room.
        Word {
            Layout.fillWidth:true;Layout.leftMargin:12;horizontalAlignment:Text.AlignRight
            text:Qt.formatDateTime(deck.now,"ddd d MMM");color:deck.look.muted;font.pixelSize:13;font.weight:500
        }
        Word {text:Qt.formatDateTime(deck.now,"HH:mm");Layout.leftMargin:8}
    }
}
