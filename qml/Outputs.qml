import QtQuick

QtObject {
    required property var screens
    property string preferred: ""
    // Ignore transient placeholders while Qt publishes the new geometry.
    readonly property var ready: screens.filter(s=>s && s.width>0 && s.height>0)
    property string fallback: ""
    // Use desktop coordinates, since connector order changes when docking.
    readonly property var middle: {
        if(ready.length<3 || ready.length%2===0)return null
        const row=ready.slice().sort((a,b)=>a.x-b.x)
        if(!row.every((s,i)=>Number.isFinite(s.x)&&(!i||s.x>row[i-1].x)))return null
        return row[Math.floor(row.length/2)]
    }
    readonly property var primary: ready.find(s=>preferred && s.name===preferred)
        ?? middle ?? ready.find(s=>s.name===fallback) ?? ready[0] ?? null
    // Hold the fallback through enumeration changes, even during a brief blackout.
    onReadyChanged: {
        if(ready.length && !ready.some(s=>s.name===fallback))fallback=ready[0].name
    }
}
