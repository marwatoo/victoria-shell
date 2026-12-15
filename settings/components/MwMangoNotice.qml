import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../wm"

// Shown at the top of every MangoWC page when config.conf does not load marwatu.conf yet.
Rectangle {
    id: root

    readonly property bool show: MangoConf.loaded && (MangoConf.missing || !MangoConf.linked)

    visible: show
    Layout.fillWidth: true
    implicitHeight: msg.implicitHeight + 28
    radius: Marwatu.cardRadius
    color: Theme.alt
    border.width: 1
    border.color: Theme.yellow

    RowLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 12
        Text {
            text: Theme.glyph(0xf02fd)
            color: Theme.yellow
            font.family: Theme.font; font.pixelSize: Theme.iconSize + 4
            Layout.alignment: Qt.AlignTop
        }
        Text {
            id: msg
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            color: Theme.fg
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
            text: root.show
                  ? (MangoConf.missing ? "mango's config was not found at " + MangoConf.confPath + ". Check Config.mangoConfig."
                                       : "Changes here are saved to " + MangoConf.overridePath + ", but your config.conf does not load that file yet.")
                  : ""
        }
        MwButton {
            visible: root.show && !MangoConf.missing
            text: "Link now"
            kind: "suggested"
            onClicked: MangoConf.link()
            Layout.alignment: Qt.AlignVCenter
        }
    }
}
