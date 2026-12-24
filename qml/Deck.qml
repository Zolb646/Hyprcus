import QtQuick

// Everything the open island shows: a tab row and the page under it.
Item {
    id: deck
    required property var shell
    required property var home
    required property date now
    property bool live: false
    readonly property var look: home
    readonly property var wanted: [560,320]
    function open() {forceActiveFocus()}
    function browse(event) {}
}
