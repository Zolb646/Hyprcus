import QtQuick

// The quiet items at the two ends of the island's edge.
Item {
    id: ends
    required property var shell
    required property var look
    required property date now
    property bool finish: false
    readonly property bool vertical: shell.vertical
}
