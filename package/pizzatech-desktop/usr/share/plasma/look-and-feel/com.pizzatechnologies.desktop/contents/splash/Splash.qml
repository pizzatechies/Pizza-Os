/*
    Pizza Technologies OS: splash shown while Plasma starts after login.
    The company logo builds itself as on the website, then shimmers, using
    the boot animation's frames, with the wordmark and a progress bar that
    fills as Plasma reports each start-up stage.
*/

import QtQuick

Rectangle {
    id: root
    color: "#07060A"

    // Set by ksplashqml as Plasma starts up (1 = just started ... 5-6 = ready)
    property int stage
    property int frame: 0 // 0-47 build-up, then 48 onwards loops the shimmer
    readonly property string art: "file:///usr/share/plymouth/themes/pizzatech/"
    readonly property real unit: Math.max(1, Math.min(width / 1920, height / 1080))

    function frameSource(f) {
        if (f < 48)
            return art + "logo-intro-" + (f < 10 ? "0" : "") + f + ".png"
        const l = (f - 48) % 36
        return art + "logo-loop-" + (l < 10 ? "0" : "") + l + ".png"
    }

    Timer {
        interval: 40 // 25 frames a second, as in the boot animation
        repeat: true
        running: true
        onTriggered: root.frame = root.frame < 48 ? root.frame + 1 : 48 + (root.frame - 47) % 36
    }

    Image {
        id: logo
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -90 * root.unit
        width: 360 * root.unit
        height: width
        sourceSize.width: 360
        sourceSize.height: 360
        smooth: true
        source: root.frameSource(root.frame)
    }

    Image {
        id: wordmark
        anchors.top: logo.bottom
        anchors.topMargin: -8 * root.unit
        anchors.horizontalCenter: parent.horizontalCenter
        width: 520 * root.unit
        fillMode: Image.PreserveAspectFit
        smooth: true
        source: root.art + "wordmark.png"
    }

    Rectangle {
        id: track
        anchors.top: wordmark.bottom
        anchors.topMargin: 44 * root.unit
        anchors.horizontalCenter: parent.horizontalCenter
        width: 320 * root.unit
        height: 4 * root.unit
        radius: height / 2
        color: Qt.rgba(0.969, 0.937, 0.898, 0.12)

        Rectangle {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            radius: parent.radius
            width: parent.width * Math.max(0.06, Math.min(1, root.stage / 5))
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: "#F8E3A3" }
                GradientStop { position: 0.4; color: "#E0B25A" }
                GradientStop { position: 0.65; color: "#F3D07E" }
                GradientStop { position: 1; color: "#B58232" }
            }
            Behavior on width {
                NumberAnimation { duration: 400; easing.type: Easing.OutCubic }
            }
        }
    }
}
