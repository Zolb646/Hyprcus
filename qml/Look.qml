import QtQuick

// Every interface color comes from the five palette entries of a theme.
QtObject {
    property var theme
    readonly property var palette: theme?.palette ?? ["#141416","#28282a","#efefef","#ddccbb","#aaaaee"]
    readonly property color bg: palette[0]
    readonly property color raised: palette[1]
    readonly property color ink: contrast(palette[2],bg)>=4.5 ? palette[2] : extreme(bg)
    readonly property color accent: contrast(palette[3],bg)>=3 ? palette[3] : ink
    readonly property color second: contrast(palette[4],bg)>=3 ? palette[4] : accent
    readonly property color surface: Qt.tint(bg,Qt.alpha(raised,.6))
    readonly property color muted: Qt.tint(ink,Qt.alpha(bg,.34))
    readonly property color line: Qt.alpha(ink,.15)
    readonly property color wash: Qt.alpha(ink,.09)
    readonly property color onAccent: on(accent)
    readonly property color onSecond: on(second)
    readonly property string family: installed(theme?.font ?? "Sans")
    // The icons come with the shell, because few desktops have the full font.
    readonly property FontLoader icons: FontLoader {source:"Symbols.ttf"}
    readonly property string symbols: icons.name
    readonly property real round: theme?.radius ?? 12
    readonly property int pace: theme?.speed ? Math.max(160,Math.min(620,107*theme.speed)) : 0
    // Distributions ship the same family as "Inter" or "Inter Variable".
    function installed(name) {
        const all=Qt.fontFamilies()
        return !all.includes(name)&&all.includes(name+" Variable") ? name+" Variable" : name
    }
    function luminance(value) {
        const c=Qt.color(value)
        const f=v=>v<=.04045?v/12.92:Math.pow((v+.055)/1.055,2.4)
        return .2126*f(c.r)+.7152*f(c.g)+.0722*f(c.b)
    }
    function contrast(a,b) {
        const x=luminance(a),y=luminance(b)
        return (Math.max(x,y)+.05)/(Math.min(x,y)+.05)
    }
    // The island is always near black, like hardware. It keeps the theme's hue and accents.
    function island(source) {
        const p=source.palette.map(c=>Qt.color(c))
        const [dark,pale]=luminance(p[0])<luminance(p[2]) ? [p[0],p[2]] : [p[2],p[0]]
        const shade=(s,l)=>Qt.hsla(Math.max(0,dark.hslHue),Math.min(s,dark.hslSaturation),l,1)
        const base=shade(.3,.03)
        const lift=c=>{
            for(let i=0;i<12&&contrast(c,base)<5;i++)c=Qt.tint(c,Qt.alpha(pale,.15))
            return c
        }
        return Object.assign({},source,{palette:[base,shade(.2,.13),pale,lift(p[3]),lift(p[4])]})
    }
    function extreme(c) { return contrast("white",c)>=contrast("black",c) ? "white" : "black" }
    function on(c) {
        const best=contrast(palette[0],c)>=contrast(palette[2],c) ? palette[0] : palette[2]
        return contrast(best,c)>=4.5 ? best : extreme(c)
    }
}
