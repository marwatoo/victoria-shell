import QtQuick

// title ........ [switch]
MwRow {
    id: row

    property bool checked: false
    signal toggled(bool value)

    clickable: true
    onClicked: row.toggled(!row.checked)

    MwSwitch { checked: row.checked; onToggled: v => row.toggled(v) }
}
