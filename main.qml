pragma ComponentBehavior: Bound
import QtCore
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ApplicationWindow {
    id: root
    width: 360
    height: 520
    visible: false
    title: "Emilua Notes"

    signal addNote(text: string)
    signal removeNote(index: int)
    property string notes: ""

    function notesPath() {
        var dir = StandardPaths.writableLocation(StandardPaths.AppDataLocation)
        return dir.toString().replace("file://", "") + "/notes.txt"
    }

    function submit() {
        if (input.text.trim().length === 0) return
        addNote(input.text)
        input.clear()
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 12

        TextField {
            id: input
            Layout.fillWidth: true
            placeholderText: "Write a one-line note"
            onAccepted: root.submit()
        }

        Button {
            Layout.fillWidth: true
            text: "Add note"
            onClicked: root.submit()
        }

        Label {
            text: "Long-press a note to delete it"
        }

        ListView {
            id: notesView
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: root.notes.length > 0 ? root.notes.split("\n").filter(
                function(note) { return note.length > 0 }) : []

            delegate: ItemDelegate {
                required property string modelData
                required property int index
                width: ListView.view.width
                text: modelData
                onPressAndHold: root.removeNote(index)
            }
        }

        Label {
            visible: root.notes.length === 0
            text: "No notes yet"
        }
    }
}
