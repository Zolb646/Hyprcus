import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Widgets

// The app is its own preview: the window shows the selected theme, the panes are its tiles.
FloatingWindow {
    id: win
    title: "Hyprcus"
    implicitWidth: 1240
    implicitHeight: 780
    color: look.bg
    visible: true
    onClosed: Qt.quit()
    readonly property string bin: Quickshell.env("HC_BIN")
    readonly property var schema: JSON.parse(schemaFile.text())
    property var rows: []
    property int index: 0
    property var theme: null
    property var edits: ({})
    property var sent: ({})
    property string status: ""
    property string current: Quickshell.env("HC_KEY")
    property string wanted: ""
    property bool switched: false
    property string monitor: "auto"
    Process {
        command:[win.bin,"monitor"];running:true
        stdout:StdioCollector {onStreamFinished:win.monitor=text.trim()||"auto"}
    }
    Timer {id:confirmDisable;interval:5000}
    property bool more: false
    property int slot: -1
    readonly property var shown: theme??schema.default
    readonly property bool slim: width<900
    readonly property bool busy: job.running
    readonly property string key: rows[index]?.key??""
    readonly property bool notch: shown.shell==="notch"
    readonly property Look look: Look {theme:win.shown}

    function select(i) {
        if(i<0||i>=rows.length)return
        index=i;theme=rows[i].theme;edits={};status="";slot=-1
    }
    function setField(k,v) {
        const doc=Object.assign({},theme);doc[k]=v;theme=doc
        edits[k]=v
    }
    function run(args) {
        if(job.running||(!theme&&!["create","import","reset","disable"].includes(args[0])))return
        if(["apply","preview","edit"].includes(args[0]))
            for(const k in edits)args.push("--set",k+"="+JSON.stringify(edits[k]))
        status="";sent=Object.assign({},edits)
        job.command=[bin,...args];job.running=true
    }
    function apply() {run(["apply",key])}
    function attempt() {run(["preview",key,"--live","10"])}
    function sample() {
        setField("color_mode","automatic")
        extract.running=false
        extract.image=theme.wallpaper
        extract.command=[bin,"palette",key,"--wallpaper",extract.image]
        extract.running=true
    }
    function setColor(i,value) {
        const palette=theme.palette.slice()
        palette[i]=value
        setField("color_mode","custom");setField("palette",palette)
    }
    function colors(mode) {
        slot=mode==="custom"?(slot<0?3:slot):-1
        if(mode==="automatic"){
            if(theme.wallpaper)sample()
            else pickWallpaper("wall")
            return
        }
        setField("color_mode",mode)
        if(mode==="original")setField("palette",rows[index].palette)
    }
    function pickWallpaper(mode) {chooser.choose(mode,["--file-selection","--title=Choose a wallpaper","--file-filter=Images | *.png *.jpg *.jpeg *.webp"])}
    function importFolder() {chooser.choose("import",["--file-selection","--directory","--title=Import a theme folder"])}
    function slug(text) {return text.toLowerCase().replace(/[^a-z0-9]+/g,"-").replace(/^[^a-z]+|-+$/g,"").slice(0,48).replace(/-+$/,"")}
    function title(k) {
        return ({gap:"Gaps",rounding:"Corners",border:"Border",blur:"Blur",speed:"Speed",outer:"Screen edge",shadow:"Shadow",active:"Focused opacity",inactive:"Other opacity",angle:"Border angle",alpha:"Panel opacity",margin:"Bar margin",height:"Bar height",radius:"Panel corners",workspace_count:"Workspaces",island_size:"Island size",
            edge:"Bar position",surface:"Surface",island_open:"Opens on",island_clock:"Clock",island_announce:"New song",dock:"Dock",dock_mode:"Dock behavior",dock_size:"Dock size",dock_zoom:"Dock magnification",dock_dots:"Open app dots",dock_bounce:"Launch animation",layout:"Tiling",motion:"Animation",reveal:"Wallpaper change",indicator:"Workspace marks",desktop:"Desktop widget",island:"Island",island_motion:"Island motion",island_content:"Island content",
            font:"Font",icons:"Icon theme",cursor:"Cursor theme",modules:"Bar modules",pins:"Dock pins",quick:"Quick controls",curve:"Animation curve",components:"App overrides"})[k]??k
    }

    FileView {id:schemaFile;path:Quickshell.env("HC_ROOT")+"/src/schema.json";blockLoading:true}
    SystemClock {id:clock;precision:SystemClock.Minutes}
    Process {
        id:catalog;command:[win.bin,"catalog"];running:true
        property bool loaded:false
        stdout:StdioCollector {onStreamFinished:{
            if(!text)return
            win.rows=JSON.parse(text)
            const pick=win.wanted||win.current
            const i=win.rows.findIndex(row=>row.key===pick)
            win.wanted=""
            // Changes made while a switch ran are not saved yet, so leave them on screen.
            if(!catalog.loaded||i!==win.index||!Object.keys(win.edits).length)win.select(i>=0?i:0)
            const initial=JSON.parse(Quickshell.env("HC_EDIT")||"null")
            if(initial&&!catalog.loaded){win.theme=initial;win.edits=Object.assign({},initial)}
            catalog.loaded=true
        }}
        stderr:StdioCollector {onStreamFinished:if(text)win.status=text.trim()}
    }
    Process {
        id:job
        stderr:StdioCollector {id:failure}
        onExited:(code,state)=>{
            const op=command[1]
            if(code!==0){win.wanted="";win.status=failure.text.trim()||"That did not work.";return}
            if(op==="apply"){
                win.current=command[2];win.switched=true
                const left={}
                for(const k in win.edits)if(JSON.stringify(win.edits[k])!==JSON.stringify(win.sent[k]))left[k]=win.edits[k]
                win.edits=left
            }
            if(["apply","rollback"].includes(op)){win.wanted=win.key;catalog.running=true}
            if(op==="monitor")win.monitor=command[2]
            if(op==="reset"||op==="disable"){
                win.current="default";win.switched=false
                win.status=op==="disable"?"Desktop restored. Schedules paused until you apply a theme.":"Desktop restored."
            }
            if(op==="rollback"){win.switched=false;readCurrent.running=true}
            if(["create","edit","import"].includes(op)){naming.close();catalog.running=true}
            if(op==="export")win.status="Exported."
        }
    }
    Process {id:readCurrent;command:[win.bin,"current"];stdout:StdioCollector {onStreamFinished:win.current=text.trim()}}
    Process {
        id:extract
        property string image
        stdout:StdioCollector {onStreamFinished:if(text&&win.theme.color_mode==="automatic"&&extract.image===win.theme.wallpaper)win.setField("palette",JSON.parse(text))}
        stderr:StdioCollector {onStreamFinished:if(text)win.status=text.trim()}
    }
    Process {
        id:chooser
        property string mode
        // A portal would open the dialog from another process, which place could not find.
        environment:({GDK_DEBUG:"no-portals"})
        function choose(m,args){
            if(!running){mode=m;command=["zenity",...args];running=true}
            place.running=false
            place.command=[win.bin,"place",String(processId)]
            place.running=true
        }
        stdout:StdioCollector {onStreamFinished:{
            const picked=text.trim()
            if(!picked)return
            if(chooser.mode==="new")naming.start(picked)
            if(chooser.mode==="wall"){
                const automatic=win.theme.color_mode==="automatic"||!win.theme.wallpaper
                win.setField("wallpaper",picked)
                if(automatic)win.sample()
            }
            if(chooser.mode==="import")win.run(["import",picked])
            if(chooser.mode==="export")win.run(["export",win.key,picked])
        }}
    }

    // The dialog is a separate window that would tile behind this one, so float it on top.
    Process {id:place}

    component Copy: Text {
        color:win.look.ink;font.family:win.look.family;font.pixelSize:15;elide:Text.ElideRight;textFormat:Text.PlainText
    }
    // Anything clickable: reachable with Tab, fired by click, Enter or Space.
    component Press: Item {
        id:press
        property string name
        readonly property bool hot:over.hovered
        signal fired()
        activeFocusOnTab:true
        opacity:enabled?1:.5
        Accessible.role:Accessible.Button;Accessible.name:name
        Keys.onReturnPressed:fired()
        Keys.onSpacePressed:fired()
        HoverHandler {id:over;cursorShape:Qt.PointingHandCursor}
        TapHandler {onTapped:press.fired()}
        Rectangle {
            z:5;anchors.fill:parent;visible:press.activeFocus
            color:"transparent";border.color:win.look.accent;border.width:2;radius:3
        }
    }
    component Line: Press {
        id:line
        property string hint
        implicitHeight:36;implicitWidth:main_.implicitWidth+(hint?keys.implicitWidth+12:0);Layout.fillWidth:true
        Copy {id:main_;anchors.verticalCenter:parent.verticalCenter;width:parent.width-keys.width;text:line.name;color:line.hot?win.look.accent:win.look.ink}
        Copy {id:keys;anchors.verticalCenter:parent.verticalCenter;anchors.right:parent.right;text:line.hint;font.pixelSize:13;color:win.look.muted}
    }
    component Choice: Flow {
        id:choice
        property var options:[]
        property string value
        signal picked(string option)
        spacing:18
        Repeater {
            model:choice.options
            Press {
                id:option
                required property var modelData
                readonly property bool on:choice.value===modelData[0]
                name:modelData[1];width:word.implicitWidth;height:32
                onFired:choice.picked(modelData[0])
                Copy {id:word;y:4;text:option.name;color:option.on||option.hot?win.look.ink:win.look.muted}
                Rectangle {anchors.bottom:parent.bottom;width:parent.width;height:2;color:win.look.accent;visible:option.on}
            }
        }
    }
    component Range: Slider {
        id:range
        required property string field
        readonly property var limits:field==="workspace_count"?[1,10]:win.schema.ranges[field]
        implicitHeight:40;padding:0
        from:limits[0];to:limits[1];stepSize:to===1?.01:1
        value:win.shown[field]
        onMoved:win.setField(field,Number(value.toFixed(2)))
        Accessible.name:win.title(field)
        background:Item {
            Copy {anchors.verticalCenter:parent.verticalCenter;text:win.title(range.field)}
            Copy {anchors.verticalCenter:parent.verticalCenter;anchors.right:parent.right;text:range.value.toFixed(range.to===1?2:0)}
            Rectangle {anchors.bottom:parent.bottom;width:parent.width;height:2;color:win.look.line}
            Rectangle {anchors.bottom:parent.bottom;width:range.visualPosition*parent.width;height:2;color:win.look.accent}
        }
        handle:Rectangle {
            x:range.visualPosition*(range.width-width);y:range.height-6;width:10;height:10;radius:5
            color:win.look.accent;visible:range.hovered||range.pressed||range.activeFocus
        }
        HoverHandler {cursorShape:Qt.SizeHorCursor}
    }
    // One channel of the color being edited, drawn over the colors it leads to.
    component Tone: Slider {
        id:tone
        required property string name
        property var stops:[]
        implicitHeight:44;padding:0;from:0;to:1
        Accessible.name:name
        background:Item {
            Copy {y:4;text:tone.name}
            Rectangle {
                anchors.bottom:parent.bottom;anchors.bottomMargin:4;width:parent.width;height:10;radius:Math.min(5,win.shown.rounding)
                gradient:Gradient {
                    orientation:Gradient.Horizontal
                    GradientStop {position:0;color:tone.stops[0]}
                    GradientStop {position:1/6;color:tone.stops[1]}
                    GradientStop {position:2/6;color:tone.stops[2]}
                    GradientStop {position:3/6;color:tone.stops[3]}
                    GradientStop {position:4/6;color:tone.stops[4]}
                    GradientStop {position:5/6;color:tone.stops[5]}
                    GradientStop {position:1;color:tone.stops[6]}
                }
            }
        }
        handle:Rectangle {
            x:tone.visualPosition*(tone.width-width);y:tone.height-18;width:8;height:18;radius:3
            color:win.look.ink;border.color:tone.activeFocus?win.look.accent:win.look.bg;border.width:2
        }
        HoverHandler {cursorShape:Qt.SizeHorCursor}
    }
    component Pane: Item {
        id:pane
        property bool focused:false
        default property alias content:sheet.data
        RectangularShadow {anchors.fill:sheet;radius:sheet.radius;blur:win.shown.shadow;color:Qt.alpha("black",win.shown.shadow?.45:0)}
        ClippingRectangle {
            id:sheet;anchors.fill:parent
            radius:Math.min(win.shown.rounding,height/2)
            color:Qt.alpha(win.look.bg,Math.max(.92,pane.focused?win.shown.active:win.shown.inactive))
            border.width:win.shown.border;border.color:pane.focused?win.look.accent:win.look.line
        }
    }

    Shortcut {enabled:!!win.theme&&!naming.visible;sequences:["Ctrl+Return","Ctrl+Enter"];onActivated:win.apply()}
    Shortcut {enabled:!!win.theme&&!naming.visible;sequence:"Ctrl+P";onActivated:win.attempt()}
    Shortcut {enabled:!!win.theme&&!naming.visible;sequence:"Ctrl+Z";onActivated:win.run(["rollback"])}

    Stage {
        id:stage;anchors.fill:parent
        look:win.look;theme:win.shown;now:clock.date;bin:win.bin
        file:naming.visible&&naming.image?naming.image:win.theme?(win.theme.wallpaper||(win.rows[win.index]?.image??"")):""
    }
    Item {
        id:area
        readonly property int pad:Math.max(4,win.shown.outer)
        anchors.fill:parent
        anchors.leftMargin:stage.leftInset+pad;anchors.rightMargin:stage.rightInset+pad
        anchors.topMargin:stage.topInset+pad;anchors.bottomMargin:stage.bottomInset+pad
        visible:catalog.loaded&&!naming.visible

        Pane {
            id:themes
            visible:win.rows.length>0
            width:win.slim?parent.width:Math.min(250,parent.width)
            height:win.slim?46:Math.min(area.height,list.contentHeight+extra.height+32)
            anchors.left:parent.left
            anchors.bottom:win.slim?settings.top:parent.bottom
            anchors.bottomMargin:win.slim?Math.max(4,win.shown.gap):0
            focused:list.activeFocus
            ListView {
                id:list
                anchors.left:parent.left;anchors.top:parent.top;anchors.topMargin:win.slim?0:12
                width:win.slim?parent.width-extra.width-40:parent.width
                height:win.slim?parent.height:parent.height-extra.height-32
                orientation:win.slim?ListView.Horizontal:ListView.Vertical
                clip:true;focus:true;activeFocusOnTab:true;boundsBehavior:Flickable.StopAtBounds
                model:win.rows;currentIndex:win.index
                highlightMoveDuration:120
                // Keep the selected theme in view when the list loads or changes shape.
                function reveal() {if(currentIndex>=0)positionViewAtIndex(currentIndex,ListView.Contain)}
                onCountChanged:Qt.callLater(reveal)
                onWidthChanged:Qt.callLater(reveal)
                onHeightChanged:Qt.callLater(reveal)
                Keys.onUpPressed:win.select(win.index-1)
                Keys.onDownPressed:win.select(win.index+1)
                Keys.onLeftPressed:win.select(win.index-1)
                Keys.onRightPressed:win.select(win.index+1)
                delegate:Rectangle {
                    id:row
                    required property var modelData
                    required property int index
                    readonly property bool on:win.index===index
                    width:win.slim?Math.min(240,label.implicitWidth+36):list.width;height:win.slim?list.height:42
                    color:on?win.look.accent:over.hovered?win.look.wash:"transparent"
                    Copy {
                        id:label
                        anchors.verticalCenter:parent.verticalCenter;x:win.slim?18:20
                        width:win.slim?parent.width-36:parent.width-40-(used.visible?used.width+8:0)
                        text:row.modelData.theme.name
                        font.family:win.look.installed(row.modelData.theme.font);font.pixelSize:win.slim?17:22
                        font.weight:row.on?600:500
                        color:row.on?win.look.onAccent:over.hovered?win.look.ink:win.look.muted
                    }
                    Copy {
                        id:used
                        visible:!win.slim&&win.current===row.modelData.key
                        anchors.right:parent.right;anchors.rightMargin:20;anchors.verticalCenter:parent.verticalCenter
                        text:"In use";font.pixelSize:12;color:row.on?win.look.onAccent:win.look.muted
                    }
                    HoverHandler {id:over;cursorShape:Qt.PointingHandCursor}
                    TapHandler {onTapped:{win.select(row.index);list.forceActiveFocus()}}
                }
            }
            GridLayout {
                id:extra
                columns:win.slim?2:1;columnSpacing:20;rowSpacing:0
                anchors.right:parent.right;anchors.bottom:parent.bottom
                anchors.rightMargin:win.slim?18:20;anchors.bottomMargin:win.slim?(parent.height-height)/2:10
                width:win.slim?implicitWidth:parent.width-40
                Line {name:"New from wallpaper";enabled:!win.busy;onFired:win.pickWallpaper("new")}
                Line {name:"Import folder";enabled:!win.busy;onFired:win.importFolder()}
            }
        }

        Pane {
            id:settings
            visible:!!win.theme
            focused:!list.activeFocus||win.slim
            readonly property int room:win.slim?area.height-46-Math.max(4,win.shown.gap):area.height
            width:win.slim?parent.width:Math.min(310,parent.width)
            height:Math.min(room,strip.height+body.height+foot.height+20)
            anchors.right:parent.right;anchors.bottom:parent.bottom
            Row {
                id:strip
                width:parent.width;height:win.slim?48:84
                Repeater {
                    model:win.shown.palette
                    Press {
                        id:swatch
                        required property string modelData
                        required property int index
                        width:strip.width*(index===0?2:1)/6;height:strip.height
                        name:["Background","Surface","Text","Accent","Second accent"][index]+" color"
                        onFired:{win.slot=win.slot===index?-1:index;scroller.contentY=0}
                        Rectangle {anchors.fill:parent;color:swatch.modelData}
                        Copy {
                            visible:swatch.hot||win.slot===swatch.index;anchors.centerIn:parent;text:"\ue3c9";font.family:win.look.symbols;font.pixelSize:20
                            color:win.look.on(swatch.modelData)
                        }
                    }
                }
            }
            Flickable {
                id:scroller
                anchors.top:strip.bottom;anchors.topMargin:10;anchors.bottom:foot.top;anchors.bottomMargin:10
                x:20;width:parent.width-40
                clip:true;contentHeight:body.height;boundsBehavior:Flickable.StopAtBounds
                ScrollBar.vertical:ScrollBar {
                    id:thumb;parent:scroller.parent;x:parent.width-8;y:scroller.y;height:scroller.height;width:4
                    contentItem:Rectangle {radius:2;color:win.look.muted;visible:thumb.size<1}
                }
                Column {
                    id:body;width:parent.width;spacing:8
                    Column {
                        id:mixer
                        visible:win.slot>=0;width:parent.width;spacing:4
                        // Kept here because grey and black forget their hue.
                        property real h:0
                        property real s:0
                        property real l:0
                        property string mine
                        readonly property string live:win.slot>=0?win.shown.palette[win.slot]:""
                        readonly property var steps:[0,1,2,3,4,5,6].map(n=>n/6)
                        onLiveChanged:{
                            hex.text=live
                            if(!live||live===mine)return
                            const c=Qt.color(live)
                            if(c.hslHue>=0)h=c.hslHue
                            s=c.hslSaturation;l=c.hslLightness
                        }
                        function mix(){mine=String(Qt.hsla(h,s,l,1));win.setColor(win.slot,mine)}
                        RowLayout {
                            width:parent.width;height:32
                            Copy {text:["Background","Surface","Text","Accent","Second accent"][win.slot]??"";font.weight:600;Layout.fillWidth:true}
                            TextInput {
                                id:hex
                                Accessible.name:"Hex color"
                                color:acceptableInput?win.look.ink:win.look.muted;font.family:win.look.family;font.pixelSize:15
                                selectByMouse:true;selectionColor:win.look.accent;selectedTextColor:win.look.onAccent;activeFocusOnTab:true
                                validator:RegularExpressionValidator {regularExpression:/^#[0-9a-fA-F]{6}$/}
                                onTextEdited:if(acceptableInput)win.setColor(win.slot,text.toLowerCase())
                                HoverHandler {cursorShape:Qt.IBeamCursor}
                            }
                        }
                        Tone {name:"Hue";width:parent.width;value:mixer.h;stops:mixer.steps.map(n=>Qt.hsla(n%1,1,.55,1));onMoved:{mixer.h=value;mixer.mix()}}
                        Tone {name:"Saturation";width:parent.width;value:mixer.s;stops:mixer.steps.map(n=>Qt.hsla(mixer.h,n,mixer.l,1));onMoved:{mixer.s=value;mixer.mix()}}
                        Tone {name:"Lightness";width:parent.width;value:mixer.l;stops:mixer.steps.map(n=>Qt.hsla(mixer.h,mixer.s,n,1));onMoved:{mixer.l=value;mixer.mix()}}
                        Line {width:parent.width;name:"Done";onFired:win.slot=-1}
                    }
                    Grid {
                        width:parent.width;columns:win.slim?2:1;columnSpacing:32;rowSpacing:8
                        readonly property real cell:win.slim?(width-columnSpacing)/2:width
                        Choice {
                            width:parent.cell
                            options:[["automatic","Wallpaper"],["original","Original"],["custom","Custom"]]
                            value:win.shown.color_mode
                            onPicked:option=>win.colors(option)
                        }
                        Choice {
                            width:parent.cell
                            options:[["notch","Notch"],["top","Top bar"],["left","Left rail"]]
                            value:win.notch?"notch":win.shown.edge
                            onPicked:option=>{
                                win.setField("shell",option==="notch"?"notch":"classic")
                                if(option!=="notch")win.setField("edge",option)
                            }
                        }
                        Choice {
                            visible:win.notch
                            width:parent.cell
                            options:[["top","Top"],["bottom","Bottom"],["left","Left"],["right","Right"]]
                            value:win.shown.edge
                            onPicked:option=>win.setField("edge",option)
                        }
                    }
                    // What the island is made of and how it behaves.
                    Grid {
                        id:traits
                        visible:win.notch
                        width:parent.width;columns:win.slim?3:1;columnSpacing:12;rowSpacing:8
                        Repeater {
                            model:[["surface",[["glass","Glass"],["clear","Clear"],["black","Black"]]],["island_open",[["click","Click"],["hover","Hover"]]],["island_clock",[["time","Time"],["date","Date and time"]]],["island_announce",[["off","Stay small"],["on","Show title"]]]]
                            Column {
                                id:trait
                                required property var modelData
                                width:(traits.width-(traits.columns-1)*12)/traits.columns;spacing:4
                                Copy {text:win.title(trait.modelData[0]);color:win.look.muted;font.pixelSize:13}
                                Choice {
                                    width:parent.width;options:trait.modelData[1]
                                    value:win.shown[trait.modelData[0]]
                                    onPicked:option=>win.setField(trait.modelData[0],option)
                                }
                            }
                        }
                    }
                    Column {
                        visible:win.notch;width:parent.width;spacing:4
                        Copy {text:"Island pages";color:win.look.muted;font.pixelSize:13}
                        Flow {
                            width:parent.width;spacing:6
                            Repeater {
                                model:[["controls","Controls"],["media","Music"],["today","Today"],["apps","Apps"],["themes","Themes"],["walls","Wallpapers"],["notifications","Notifications"]]
                                Rectangle {
                                    id:chip
                                    required property var modelData
                                    readonly property var held:win.shown.tabs??[]
                                    readonly property bool on:held.includes(modelData[0])
                                    width:caption.implicitWidth+24;height:30;radius:Math.min(15,win.look.round)
                                    color:on?win.look.accent:"transparent";border.width:on?0:1;border.color:win.look.line
                                    Accessible.role:Accessible.CheckBox
                                    Accessible.name:modelData[1]
                                    Copy {
                                        id:caption
                                        anchors.centerIn:parent;text:chip.modelData[1];font.pixelSize:13
                                        color:chip.on?win.look.onAccent:win.look.ink
                                    }
                                    HoverHandler {cursorShape:Qt.PointingHandCursor}
                                    // The last page stays. A page switched back on goes to the end.
                                    TapHandler {
                                        onTapped:{
                                            const key=chip.modelData[0]
                                            const next=chip.on?chip.held.filter(k=>k!==key):[...chip.held,key]
                                            if(next.length)win.setField("tabs",next)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    Grid {
                        id:main
                        width:parent.width;columns:win.slim?2:1;columnSpacing:32;rowSpacing:2
                        Repeater {
                            model:["gap","rounding","border","blur","speed"]
                            Range {
                                required property string modelData
                                field:modelData;width:win.slim?(main.width-32)/2:main.width
                            }
                        }
                    }
                    RowLayout {
                        width:parent.width;spacing:12
                        Line {name:"Change wallpaper";onFired:win.pickWallpaper("wall")}
                        Line {name:win.more?"Fewer settings":"All settings";Layout.fillWidth:false;onFired:win.more=!win.more}
                    }
                    Column {
                        visible:win.more;width:parent.width;spacing:8
                        Repeater {
                            model:win.more?["outer","shadow","active","inactive","angle","radius","alpha","workspace_count",...(win.shown.dock==="off"?[]:["dock_size","dock_zoom"]),...(win.notch?[]:["height","margin","island_size"])]:[]
                            Range {required property string modelData;field:modelData;width:body.width}
                        }
                        Repeater {
                            model:win.more?["layout","motion","reveal","dock","dock_mode","dock_dots","dock_bounce","desktop",...(win.notch?[]:["edge","indicator","island","island_motion","island_content"])]:[]
                            Column {
                                id:group
                                visible:!modelData.startsWith("dock_")||win.shown.dock!=="off"
                                required property string modelData
                                width:body.width;topPadding:8
                                Copy {text:win.title(group.modelData);color:win.look.muted;font.pixelSize:13}
                                Choice {
                                    width:parent.width;value:win.shown[group.modelData]
                                    options:win.schema.choices[group.modelData].map(x=>[x,({slidevert:"Slide up",slidefade:"Slide and fade",hide:"Auto hide",float:"Over windows",reserve:"Keep space"})[x]??x[0].toUpperCase()+x.slice(1)])
                                    onPicked:option=>win.setField(group.modelData,option)
                                }
                            }
                        }
                        Repeater {
                            model:win.more?["font","icons","cursor",...(win.notch?[]:["modules","quick"]),"pins","curve","components"]:[]
                            Column {
                                id:entry
                                required property string modelData
                                readonly property var held:win.shown[modelData]
                                width:body.width;topPadding:8
                                Copy {text:win.title(entry.modelData);color:win.look.muted;font.pixelSize:13}
                                TextField {
                                    id:input
                                    width:parent.width;height:34;leftPadding:0;color:win.look.ink;selectByMouse:true
                                    selectionColor:win.look.accent;selectedTextColor:win.look.onAccent
                                    font.family:win.look.family;font.pixelSize:15
                                    background:Item {Rectangle {anchors.bottom:parent.bottom;width:parent.width;height:2;color:input.activeFocus?win.look.accent:win.look.line}}
                                    text:typeof entry.held==="string"?entry.held:JSON.stringify(entry.held)
                                    onEditingFinished:{
                                        const was=typeof entry.held==="string"?entry.held:JSON.stringify(entry.held)
                                        if(text===was)return
                                        try{win.setField(entry.modelData,typeof entry.held==="string"?text:JSON.parse(text))}
                                        catch(e){win.status=win.title(entry.modelData)+" is not valid JSON."}
                                    }
                                }
                            }
                        }
                        Item {width:1;height:4}
                        ColumnLayout {
                            width:parent.width;spacing:0
                            enabled:!win.busy
                            Line {name:"Save as a new theme";onFired:naming.start("")}
                            Line {name:"Export";onFired:chooser.choose("export",["--file-selection","--save","--title=Export theme"])}
                            Line {name:"Set up Chrome";onFired:{
                                if(win.current==="default")win.status="Apply a theme before connecting Chrome."
                                else Quickshell.execDetached([win.bin,"chrome"])
                            }}
                            Line {visible:!!win.rows[win.index]?.changed;name:"Remove my changes to this theme";onFired:{win.edits={};win.run(["apply",win.key,"--original"])}}
                            Copy {
                                Layout.fillWidth:true
                                text:win.monitor==="auto"||Quickshell.screens.some(s=>s.name===win.monitor)
                                    ?"Bar and island display":win.monitor+" disconnected · using a fallback"
                            }
                            Choice {
                                Layout.fillWidth:true
                                options:[["auto","Automatic"],...Quickshell.screens.filter(s=>s?.name).map(s=>[s.name,s.name])]
                                value:win.monitor
                                onPicked:option=>win.run(["monitor",option])
                            }
                            Line {name:"Restore my own desktop";onFired:win.run(["reset"])}
                        }
                    }
                }
            }
            Column {
                id:foot
                anchors.bottom:parent.bottom;width:parent.width
                Copy {
                    visible:!!win.status;x:20;width:parent.width-40;bottomPadding:8
                    text:win.status;wrapMode:Text.Wrap;maximumLineCount:4;font.pixelSize:13
                }
                Line {
                    x:20;width:parent.width-40;enabled:!win.busy
                    name:confirmDisable.running?"Confirm restore and pause schedules":"Disable Hyprcus"
                    onFired:{
                        if(!confirmDisable.running){confirmDisable.start();return}
                        confirmDisable.stop();win.run(["disable"])
                    }
                }
                Line {visible:win.switched;x:20;width:parent.width-40;name:"Undo";hint:"Ctrl Z";enabled:!win.busy;onFired:win.run(["rollback"])}
                Line {
                    x:20;width:parent.width-40;height:42;hint:"Ctrl P";enabled:!win.busy;onFired:win.attempt()
                    name:win.busy&&job.command[1]==="preview"?"Trying, then switching back":"Try for 10 seconds"
                }
                Press {
                    width:parent.width;height:56;name:win.busy&&job.command[1]==="apply"?"Applying":"Apply"
                    enabled:!win.busy;onFired:win.apply()
                    Rectangle {anchors.fill:parent;color:parent.hot?Qt.tint(win.look.accent,Qt.alpha(win.look.ink,.18)):win.look.accent}
                    Copy {x:20;anchors.verticalCenter:parent.verticalCenter;text:parent.name;font.pixelSize:17;font.weight:600;color:win.look.onAccent}
                    Copy {anchors.right:parent.right;anchors.rightMargin:20;anchors.verticalCenter:parent.verticalCenter;text:"Ctrl Enter";font.pixelSize:13;color:win.look.onAccent}
                }
            }
        }

        Pane {
            visible:!win.rows.length
            focused:true
            anchors.centerIn:parent;width:Math.min(380,parent.width);height:start.height+48
            ColumnLayout {
                id:start
                x:24;y:24;width:parent.width-48;spacing:4
                Copy {text:"Start with a wallpaper";font.pixelSize:22;font.weight:600}
                Copy {text:"Its colors become the theme.";color:win.look.muted;Layout.bottomMargin:12}
                Line {name:"Choose a wallpaper";onFired:win.pickWallpaper("new")}
                Line {name:"Import folder";onFired:win.importFolder()}
                Copy {visible:!!win.status;text:win.status;wrapMode:Text.Wrap;Layout.fillWidth:true;font.pixelSize:13}
            }
        }
    }

    // Names a new theme. With an image it creates one, without it saves the current edits.
    Pane {
        id:naming
        property string image
        readonly property string id_:win.slug(field.text)
        // The file name without an "author-" prefix, cut at a word to fit the field.
        function suggest(path) {
            const name=path.split("/").pop().replace(/\.[^.]+$/,"").replace(/^[^A-Z_]+-(?=[A-Z])/,"").replace(/[_-]+/g," ").trim()
            return name.length<=24?name:name.slice(0,25).replace(/\s+\S*$/,"").replace(/(\s+(a|an|and|at|by|in|of|on|the|to|with))+$/i,"").slice(0,24)
        }
        function start(path) {
            image=path;win.status=""
            field.text=path?suggest(path):""
            visible=true;field.forceActiveFocus();field.selectAll()
        }
        function close() {visible=false;image="";list.forceActiveFocus()}
        function save() {
            if(!id_||win.busy)return
            const args=image?["create",id_,"--wallpaper",image]:["edit",win.key,"--save-as",id_]
            win.run(args);win.wanted=id_
        }
        visible:false;focused:true
        anchors.centerIn:parent;width:Math.min(420,parent.width-24);height:form.height+72
        Column {
            id:form
            width:parent.width;y:24
            Copy {x:24;text:"Name this theme";color:win.look.muted}
            TextField {
                id:field
                x:24;width:parent.width-48;height:52;leftPadding:0;selectByMouse:true;maximumLength:60
                color:win.look.ink;selectionColor:win.look.accent;selectedTextColor:win.look.onAccent
                font.family:win.look.family;font.pixelSize:24;font.weight:600
                background:Item {Rectangle {anchors.bottom:parent.bottom;width:parent.width;height:2;color:win.look.accent}}
                onAccepted:naming.save()
                Keys.onEscapePressed:naming.close()
            }
            Copy {
                x:24;width:parent.width-48;topPadding:8;bottomPadding:16;font.pixelSize:13;wrapMode:Text.Wrap;maximumLineCount:4
                color:win.status?win.look.ink:win.look.muted
                text:win.status||(naming.id_?"Saved as "+naming.id_:"Use at least one letter, a to z.")
            }
        }
        Row {
            anchors.bottom:parent.bottom;width:parent.width;height:48
            Press {
                width:parent.width/2;height:48;name:"Cancel";onFired:naming.close()
                Copy {anchors.centerIn:parent;text:parent.name}
            }
            Press {
                width:parent.width/2;height:48;name:win.busy?"Creating":naming.image?"Create":"Save";enabled:!!naming.id_&&!win.busy;onFired:naming.save()
                Rectangle {anchors.fill:parent;color:win.look.accent}
                Copy {anchors.centerIn:parent;text:parent.name;font.weight:600;color:win.look.onAccent}
            }
        }
    }
}
