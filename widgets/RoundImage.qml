import QtQuick
import QtQuick.Effects

// A picture cropped to a circle (the account picture of the lock screen). Own file + Loader, like LockBlur.qml.
Item {
    id: root

    property url source
    readonly property int status: img.status
    signal failed()

    Image {
        id: img
        anchors.fill: parent
        source: root.source
        fillMode: Image.PreserveAspectCrop
        sourceSize.width: Math.max(64, root.width * 2)
        asynchronous: true
        smooth: true
        mipmap: true
        visible: false
        onStatusChanged: if (status === Image.Error) root.failed()
    }
    // the mask: white disc on transparent
    Item {
        id: disc
        anchors.fill: parent
        visible: false
        layer.enabled: true
        Rectangle { anchors.fill: parent; radius: width / 2; color: "white" }
    }
    MultiEffect {
        anchors.fill: parent
        source: img
        maskEnabled: true
        maskSource: disc
        visible: img.status === Image.Ready
    }
}
