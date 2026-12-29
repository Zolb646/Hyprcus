import QtQuick
import QtTest
import "../qml" as Shell

TestCase {
    name: "Outputs"
    Shell.Outputs {id:outputs;screens:[]}
    function test_middle_display() {
        failOnWarning(/.*/)
        const left={name:"eDP-1",x:-1280,width:1280,height:720}
        const center={name:"DP-1",x:0,width:1920,height:1080}
        const portrait={name:"DP-2",x:1920,width:1080,height:1920}
        outputs.preferred=""
        outputs.screens=[portrait,left,center]
        compare(outputs.primary,center)
        outputs.preferred=left.name
        compare(outputs.primary,left)
        outputs.screens=[portrait,center]
        verify(outputs.primary!==left)
        outputs.screens=[center,portrait,left]
        compare(outputs.primary,left)
        outputs.preferred=""
        compare(outputs.primary,center)
    }
    function test_dock_cycle() {
        failOnWarning(/.*/)
        const laptop={name:"eDP-1",width:1280,height:720}
        const desk={name:"DP-2",width:1920,height:1080}
        const other={name:"HDMI-A-1",width:900,height:1600}
        outputs.preferred=desk.name
        outputs.screens=[laptop,desk]
        compare(outputs.primary,desk)
        outputs.screens=[null,laptop,{name:desk.name,width:0,height:0}]
        compare(outputs.ready.length,1)
        compare(outputs.primary,laptop)
        outputs.screens=[other,laptop]
        compare(outputs.primary,laptop)
        outputs.screens=[]
        compare(outputs.primary,null)
        outputs.screens=[other,laptop,desk]
        compare(outputs.primary,desk)
        outputs.preferred=""
        compare(outputs.primary,laptop)
    }
}
