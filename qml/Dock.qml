import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets

Item {
    id: tray
    required property var pins
    required property bool vertical
    required property var look
    required property bool animate
    // Which screen edge the dock sits on. Names, menus and growing icons go the other way.
    property string side: "bottom"
    property int size: 38
    property real zoom: 1.15
    property bool dots: true
    property bool bounce: true
    // Set by the window: whether the pointer is on the dock and where along it.
    property bool hot: false
    property real at: 0
    // False while the pointer is in the window but off the dock, as it is after a click that closed the menu.
    property bool over: true
    signal launch(string key)

    readonly property int pad: 8
    readonly property int inset: 7
    readonly property int gap: 5
    readonly property int cell: size+8
    readonly property int grow: Math.ceil(size*(zoom-1))
    // Space the window leaves past each end for spreading icons and a menu, and beside the dock for names.
    readonly property int spare: Math.max(70,Math.ceil(cell*(zoom-1)*2.6)+4)
    readonly property int room: vertical?190+grow:Math.max(38+grow,124)
    readonly property bool busy: menu!==""||drag>=0
    // Hyprland hands the pointer to a window that opens or comes forward, so a click keeps the dock out for a moment.
    readonly property bool held: hold.running
    Timer {id:hold;interval:1500}
    // What takes the pointer: the row as it is spread now, and the icons that grew out of it.
    readonly property rect reach: {
        const long=spread.w+2*pad,out=grow*swell
        return vertical?Qt.rect(side==="right"?-out:0,spread.start,width+out,long):Qt.rect(spread.start,-out,long,height+out)
    }

    // Pinned apps and the order of icons belong to the user, not to a theme.
    property var saved: []
    property bool ready: false
    property var keys: []
    property int front: 0
    property string menu: ""
    property int drag: -1
    property real pull: 0
    property real last: 0
    property real swell: hot&&over&&!busy&&zoom>1?1:0
    Behavior on swell {NumberAnimation {duration:tray.animate?140:0;easing.type:Easing.OutCubic}}
    onAtChanged:if(hot)last=at-pad
    onHotChanged:{if(hot)last=at-pad;else menu=""}

    FileView {
        id:file
        path:(Quickshell.env("HYTHEME_HOME")||Quickshell.env("HOME")+"/.local/share/hytheme")+"/dock.json"
        blockWrites:true;printErrors:false
        // Each monitor has a dock: one that keeps or drops an app tells the others through the file.
        watchChanges:true;onFileChanged:reload()
        onLoaded:{
            try {
                const order=JSON.parse(text()).order
                if(Array.isArray(order))tray.saved=order.filter(k=>typeof k==="string")
            } catch(e) {}
            tray.ready=true;tray.sync()
        }
        onLoadFailed:{tray.ready=true;tray.sync()}
    }
    function store(order) {saved=order;file.setText(JSON.stringify({order:order}))}

    // The application list loads late and is replaced on every rescan, so read it again each time and keep only text.
    function about(id) {
        const known=DesktopEntries.applications.values.length
        const entry=known?DesktopEntries.heuristicLookup(id):null
        return {name:entry?.name??id,icon:entry?.icon??""}
    }
    function picture(icon) {return icon.startsWith("/")?"file://"+icon:icon?Quickshell.iconPath(icon,true):""}
    function windows(id) {return ToplevelManager.toplevels.values.filter(w=>w.appId.toLowerCase()===id.toLowerCase())}
    Starter {id:starter}
    function start(id) {starter.open(DesktopEntries.heuristicLookup(id))}
    readonly property var names:({apps:"Applications",terminal:"Terminal",files:"Files",media:"Now playing",settings:"Controls",appearance:"Appearance"})

    // Kept icons first, in the user's order, then other open apps after a divider.
    readonly property var wanted: {
        const has=(list,k)=>list.some(x=>x.toLowerCase()===k.toLowerCase())
        const kept=[],open=[]
        for(const k of saved.concat(pins))
            if((k.startsWith("app:")||pins.includes(k))&&!has(kept,k))kept.push(k)
        for(const w of ToplevelManager.toplevels.values) {
            const k="app:"+w.appId
            if(!w.appId||["foot","org.gnome.nautilus","org.quickshell"].includes(w.appId.toLowerCase())||has(kept,k)||has(open,k))continue
            if(about(w.appId).icon)open.push(k)
        }
        return {kept:kept,all:kept.concat(open.length?["|",...open.slice(0,5)]:[])}
    }
    onWantedChanged:sync()
    // Replacing the list rebuilds every icon, so only do it when the list really differs.
    function sync() {
        // A window that opens in the middle of a drag waits until the icon is dropped.
        if(!ready||drag>=0)return
        if(JSON.stringify(wanted.all)!==JSON.stringify(keys))keys=wanted.all
        if(menu!==""&&!keys.includes(menu))menu=""
        front=wanted.kept.length
    }
    function pick(what) {
        const key=menu,id=key.slice(4),kept=keys.slice(0,front)
        menu=""
        if(what==="new")start(id)
        else if(what==="close")windows(id).forEach(w=>w.close())
        else store(kept.includes(key)?kept.filter(k=>k!==key):kept.concat([key]))
    }
    // Where the dragged icon would land.
    readonly property int slot: drag<0?-1:Math.max(0,Math.min(front-1,Math.round(drag+pull/(cell+gap))))
    function drop() {
        const from=drag,to=slot
        drag=-1;pull=0
        if(from>=0&&from!==to) {
            const kept=keys.slice(0,front)
            kept.splice(to,0,kept.splice(from,1)[0])
            store(kept)
        }
        sync()
    }

    readonly property var plan: {
        const tiles=[];let p=0
        for(const k of keys){const b=k==="|"?10:cell;tiles.push({p:p,b:b,fixed:k==="|"});p+=b+gap}
        return {tiles:tiles,span:Math.max(0,p-gap)}
    }
    // Icons near the pointer grow, and the row spreads so the one under the pointer stays there.
    readonly property var spread: {
        const far=2.5*(cell+gap),k=(zoom-1)*swell
        let q=0
        const tiles=plan.tiles.map(t=>{
            const d=Math.abs(last-(t.p+t.b/2))
            const s=t.fixed||!k||d>=far?1:1+k*Math.pow(Math.cos(Math.PI*d/(2*far)),2)
            const r={q:q,s:s,l:t.b*s}
            q+=r.l+gap
            return r
        })
        const w=Math.max(0,q-gap)
        return {tiles:tiles,w:w,start:plan.span?-(w-plan.span)*Math.max(0,Math.min(1,last/plan.span)):0}
    }

    visible:keys.length>0
    implicitWidth:vertical?cell+2*inset:plan.span+2*pad
    implicitHeight:vertical?plan.span+2*pad:cell+2*inset
    Rectangle {
        x:tray.vertical?0:tray.spread.start;y:tray.vertical?tray.spread.start:0
        width:tray.vertical?tray.width:tray.spread.w+2*tray.pad;height:tray.vertical?tray.spread.w+2*tray.pad:tray.height
        radius:tray.look.round
        color:Qt.alpha(tray.look.bg,.92)
        border.color:tray.look.line
    }
    // A click anywhere else puts the menu away.
    Item {
        visible:tray.menu!=="";x:-3000;y:-3000;width:6000;height:6000
        TapHandler {acceptedButtons:Qt.AllButtons;onTapped:tray.menu=""}
    }
    Repeater {
        model:tray.keys
        Item {
            id:tile
            required property string modelData
            required property int index
            readonly property bool divider:modelData==="|"
            readonly property bool app:modelData.startsWith("app:")
            readonly property string appId:app?modelData.slice(4):""
            readonly property var info:app?tray.about(appId):null
            readonly property var wins:app?tray.windows(appId):[]
            readonly property bool kept:index<tray.front
            readonly property bool held:tray.drag===index
            readonly property var spot:tray.spread.tiles[index]??({q:0,s:1,l:tray.cell})
            // Other icons step aside for the one being dragged.
            property real aside:{
                if(tray.drag<0||held||!kept)return 0
                if(tray.drag<index&&index<=tray.slot)return -tray.cell-tray.gap
                if(tray.slot<=index&&index<tray.drag)return tray.cell+tray.gap
                return 0
            }
            Behavior on aside {NumberAnimation {duration:tray.animate?160:0;easing.type:Easing.OutCubic}}
            readonly property real reachPull:Math.max(-index,Math.min(tray.front-1-index,tray.pull/(tray.cell+tray.gap)))*(tray.cell+tray.gap)
            readonly property real along:tray.pad+tray.spread.start+spot.q+aside+(held?reachPull:0)
            readonly property real deep:divider?tray.cell:tray.cell*spot.s
            property bool starting:false
            property real hop:0
            x:tray.vertical?(tray.side==="right"?tray.width-tray.inset-deep:tray.inset):along
            y:tray.vertical?along:tray.height-tray.inset-deep
            width:tray.vertical?deep:spot.l;height:tray.vertical?spot.l:deep
            z:held?2:0
            function go() {
                hold.restart()
                if(!app){tray.launch(modelData);return}
                if(!wins.length) {
                    tray.start(appId)
                    if(tray.bounce&&tray.animate){starting=true;patience.restart()}
                    return
                }
                const now=wins.findIndex(w=>w.activated)
                wins[(now+1)%wins.length].activate()
            }
            Timer {id:patience;interval:4000;onTriggered:tile.starting=false}
            SequentialAnimation {
                running:tile.starting&&!tile.wins.length;loops:Animation.Infinite
                onRunningChanged:if(!running)tile.hop=0
                NumberAnimation {target:tile;property:"hop";to:tray.size*.34;duration:250;easing.type:Easing.OutQuad}
                NumberAnimation {target:tile;property:"hop";to:0;duration:250;easing.type:Easing.InQuad}
                PauseAnimation {duration:80}
            }
            Rectangle {
                visible:tile.divider;anchors.centerIn:parent
                width:tray.vertical?tray.size*.7:1;height:tray.vertical?1:tray.size*.7;color:tray.look.line
            }
            Item {
                id:face
                visible:!tile.divider
                width:tray.size*tile.spot.s;height:width
                x:(tile.width-width)/2+(tray.side==="left"?tile.hop:tray.side==="right"?-tile.hop:0)
                y:(tile.height-height)/2-(tray.side==="bottom"?tile.hop:0)
                scale:tap.pressed&&!tile.held?.92:1
                Behavior on scale {NumberAnimation {duration:tray.animate?155:0;easing.type:Easing.OutCubic}}
                Image {
                    id:art
                    anchors.fill:parent
                    sourceSize:Qt.size(128,128);fillMode:Image.PreserveAspectFit
                    source:tile.divider?"":tile.app?tray.picture(tile.info.icon):"file://"+Quickshell.env("HC_ROOT")+"/assets/dock/"+tile.modelData+".svg"
                }
                // Some icon themes and packages have no picture for an app.
                Rectangle {
                    visible:tile.app&&art.status!==Image.Ready&&art.status!==Image.Loading
                    anchors.fill:parent;radius:width*.26;color:tray.look.raised
                    Text {anchors.centerIn:parent;text:(tile.info?.name??"").charAt(0).toUpperCase();color:tray.look.ink;font.family:tray.look.family;font.pixelSize:parent.width*.47;font.weight:600}
                }
            }
            Rectangle {
                readonly property bool on:tile.wins.some(w=>w.activated)
                readonly property int run:on?11:4
                visible:tray.dots&&tile.wins.length>0
                width:tray.vertical?3:run;height:tray.vertical?run:3;radius:2
                x:tray.vertical?(tray.side==="left"?-5:tile.width+2):(tile.width-width)/2
                y:tray.vertical?(tile.height-height)/2:tile.height+1
                color:on?tray.look.accent:tray.look.muted
            }
            HoverHandler {id:over;enabled:!tile.divider;cursorShape:Qt.PointingHandCursor}
            // Drawn in the dock's own window: a popup would take the pointer and hide the dock.
            Rectangle {
                id:tag
                x:tray.side==="left"?parent.width+14:tray.side==="right"?-width-14:(parent.width-width)/2
                y:tray.vertical?(parent.height-height)/2:-height-12
                width:Math.min(170,word.implicitWidth+20);height:26;radius:8
                color:tray.look.bg;border.color:tray.look.line
                opacity:0;visible:opacity>0
                states:State {name:"on";when:over.hovered&&!!word.text&&!tray.busy;PropertyChanges {tag.opacity:1}}
                transitions:Transition {to:"on";SequentialAnimation {PauseAnimation {duration:350}NumberAnimation {property:"opacity";duration:tray.animate?120:0}}}
                Text {
                    id:word
                    anchors.centerIn:parent;width:Math.min(implicitWidth,150);elide:Text.ElideRight;textFormat:Text.PlainText
                    text:tile.app?tile.info.name:(tray.names[tile.modelData]??"")
                    color:tray.look.ink;font.family:tray.look.family;font.pixelSize:13
                }
            }
            TapHandler {
                id:tap;enabled:!tile.divider
                // A click that only puts the menu away should not also open something.
                property bool shut:false
                onPressedChanged:if(pressed)shut=tray.menu!==""
                onTapped:if(!shut)tile.go()
            }
            TapHandler {
                acceptedButtons:Qt.RightButton;enabled:tile.app
                onTapped:tray.menu=tray.menu===tile.modelData?"":tile.modelData
            }
            DragHandler {
                target:null
                enabled:tile.kept&&tray.front>1&&tray.menu===""
                xAxis.enabled:!tray.vertical;yAxis.enabled:tray.vertical
                onActiveTranslationChanged:if(active)tray.pull=tray.vertical?activeTranslation.y:activeTranslation.x
                onActiveChanged:{if(active){tray.pull=0;tray.drag=tile.index}else if(tray.drag===tile.index)tray.drop()}
            }
        }
    }
    Rectangle {
        id:sheet
        readonly property int at:tray.keys.indexOf(tray.menu)
        readonly property int open:at<0?0:tray.windows(tray.menu.slice(4)).length
        readonly property var rows:at<0?[]:[[open?"New window":"Open","new"],[at<tray.front?"Remove from Dock":"Keep in Dock","keep"],...(open?[[open>1?"Close all":"Close","close"]]:[])]
        readonly property real mid:at<0?0:tray.pad+tray.plan.tiles[at].p+tray.cell/2
        function within(v,size,whole) {return Math.max(4-tray.spare,Math.min(whole+tray.spare-4-size,v))}
        visible:at>=0;z:5
        width:176;height:rows.length*32+10;radius:12
        color:tray.look.bg;border.color:tray.look.line
        x:tray.vertical?(tray.side==="left"?tray.width+10:-width-10):within(mid-width/2,width,tray.width)
        y:tray.vertical?within(mid-height/2,height,tray.height):-height-10
        Column {
            x:5;y:5;width:parent.width-10
            Repeater {
                model:sheet.rows
                Rectangle {
                    id:row
                    required property var modelData
                    width:parent.width;height:32;radius:8
                    color:on.hovered?tray.look.raised:"transparent"
                    Text {
                        anchors.verticalCenter:parent.verticalCenter;x:10;width:parent.width-20;elide:Text.ElideRight;textFormat:Text.PlainText
                        text:row.modelData[0];color:tray.look.ink;font.family:tray.look.family;font.pixelSize:13
                    }
                    HoverHandler {id:on;cursorShape:Qt.PointingHandCursor}
                    // Takes the click for itself, so the rule above does not close the menu first.
                    TapHandler {gesturePolicy:TapHandler.ReleaseWithinBounds;onTapped:tray.pick(row.modelData[1])}
                }
            }
        }
    }
}
