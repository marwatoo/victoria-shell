import QtQuick
import QtQuick.Effects
import QtQuick.Window

// Real blur of `source` (the lock screen picture). Lives in its own file and is created by a Loader, so a Qt without
// QtQuick.Effects can only lose the blur - never the lock screen. `amount` is 0..1.
Item {
    id: root

    property Item source
    property real amount: 0.7

    // render the picture into a texture at full pixel size first, so the blur never works on a shrunken copy
    ShaderEffectSource {
        id: tex
        sourceItem: root.source
        anchors.fill: parent
        visible: false
        smooth: true
        mipmap: true
        live: false
        textureSize: Qt.size(Math.ceil(root.width * Screen.devicePixelRatio), Math.ceil(root.height * Screen.devicePixelRatio))
    }
    MultiEffect {
        anchors.fill: parent
        source: tex
        blurEnabled: root.amount > 0
        blur: root.amount
        blurMax: 64
        autoPaddingEnabled: false
    }
}
