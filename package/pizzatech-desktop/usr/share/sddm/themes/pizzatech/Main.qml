/*
    Pizza Technologies OS login screen (SDDM, Qt 6).

    Uses only QtQuick and QtQuick.Controls.Basic, so it does not depend on any
    KDE theme package. Colours are the brand palette from tools/make_art.py.
*/

import QtQuick
import QtQuick.Controls.Basic

Rectangle {
    id: root
    width: 1920
    height: 1080
    color: palette_.night

    // Brand palette from the company website (pizzatechnologies.dpdns.org)
    QtObject {
        id: palette_
        readonly property color night: "#07060A"
        readonly property color night2: "#0D0A12"
        readonly property color raised: "#241E2B"
        readonly property color line: "#2E2836"
        readonly property color cream: "#F7EFE5"
        readonly property color muted: "#A99D92"
        readonly property color gold: "#E0B25A"
        readonly property color goldLight: "#F8E3A3"
        readonly property color goldMid: "#F3D07E"
        readonly property color goldDark: "#B58232"
        readonly property color ink: "#141019"
        readonly property color coral: "#E86A5A"
    }

    readonly property real unit: Math.max(0.75, Math.min(width / 1920, height / 1080))
    readonly property string art: "file:///usr/share/plymouth/themes/pizzatech/"
    property bool busy: false
    // The logo builds itself as on the website (48 frames), then shimmers
    // (36 frames) while signing in. Frames come from the boot animation.
    property int introFrame: 0
    property int loopFrame: 0
    readonly property bool introDone: introFrame >= 47

    function logIn() {
        if (busy || userField.text.length === 0)
            return
        busy = true
        message.text = ""
        sddm.login(userField.text, passwordField.text, sessionBox.currentIndex)
    }

    Connections {
        target: sddm
        function onLoginFailed() {
            root.busy = false
            passwordField.text = ""
            passwordField.forceActiveFocus()
            message.text = "That username or password is wrong. Try again."
        }
        function onInformationMessage(text) {
            message.text = text
        }
    }

    // Wallpaper
    Image {
        anchors.fill: parent
        source: config.background ? config.background : "file:///usr/share/backgrounds/pizzatech/pizzatech-dark.png"
        fillMode: Image.PreserveAspectCrop
        asynchronous: false
        smooth: true
    }

    // Clock, top right
    Column {
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: 48 * root.unit
        spacing: 2 * root.unit
        Text {
            id: clock
            anchors.right: parent.right
            color: palette_.cream
            font.pixelSize: 56 * root.unit
            font.weight: Font.Light
            text: Qt.formatTime(new Date(), Qt.locale().timeFormat(Locale.ShortFormat))
        }
        Text {
            id: date
            anchors.right: parent.right
            color: palette_.muted
            font.pixelSize: 20 * root.unit
            text: Qt.formatDate(new Date(), Qt.locale().dateFormat(Locale.LongFormat))
        }
        Timer {
            interval: 1000
            repeat: true
            running: true
            onTriggered: {
                clock.text = Qt.formatTime(new Date(), Qt.locale().timeFormat(Locale.ShortFormat))
                date.text = Qt.formatDate(new Date(), Qt.locale().dateFormat(Locale.LongFormat))
            }
        }
    }

    // Sign-in card, on the empty left side of the wallpaper
    Rectangle {
        id: card
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -40 * root.unit
        x: Math.max(32 * root.unit, parent.width * 0.08)
        width: 440 * root.unit
        height: form.implicitHeight + 64 * root.unit
        radius: 18 * root.unit
        color: Qt.rgba(0.051, 0.039, 0.071, 0.88)
        border.color: palette_.line
        border.width: 1

        Column {
            id: form
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 32 * root.unit
            spacing: 14 * root.unit

            Image {
                id: logo
                anchors.horizontalCenter: parent.horizontalCenter
                width: 190 * root.unit
                height: width
                sourceSize.width: 360
                sourceSize.height: 360
                smooth: true
                source: root.introDone && (root.busy || root.loopFrame !== 0)
                        ? root.art + "logo-loop-" + (root.loopFrame < 10 ? "0" : "") + root.loopFrame + ".png"
                        : root.art + "logo-intro-" + (root.introFrame < 10 ? "0" : "") + root.introFrame + ".png"
                Timer {
                    interval: 40 // 25 frames a second, as in the boot animation
                    repeat: true
                    running: !root.introDone || root.busy || root.loopFrame !== 0
                    onTriggered: {
                        if (!root.introDone)
                            root.introFrame++
                        else
                            root.loopFrame = (root.loopFrame + 1) % 36
                    }
                }
            }

            Image {
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width * 0.85
                fillMode: Image.PreserveAspectFit
                smooth: true
                source: root.art + "wordmark.png"
            }

            Item { width: 1; height: 6 * root.unit }

            TextField {
                id: userField
                width: parent.width
                height: 48 * root.unit
                text: userModel.lastUser
                placeholderText: "Username"
                placeholderTextColor: palette_.muted
                color: palette_.cream
                selectionColor: palette_.goldDark
                selectedTextColor: palette_.cream
                font.pixelSize: 18 * root.unit
                leftPadding: 16 * root.unit
                enabled: !root.busy
                background: Rectangle {
                    radius: 10 * root.unit
                    color: palette_.night2
                    border.width: userField.activeFocus ? 2 : 1
                    border.color: userField.activeFocus ? palette_.gold : palette_.line
                }
                KeyNavigation.tab: passwordField
                Keys.onReturnPressed: passwordField.forceActiveFocus()
                Keys.onEnterPressed: passwordField.forceActiveFocus()
            }

            TextField {
                id: passwordField
                width: parent.width
                height: 48 * root.unit
                echoMode: TextInput.Password
                passwordCharacter: "•"
                placeholderText: "Password"
                placeholderTextColor: palette_.muted
                color: palette_.cream
                selectionColor: palette_.goldDark
                selectedTextColor: palette_.cream
                font.pixelSize: 18 * root.unit
                leftPadding: 16 * root.unit
                enabled: !root.busy
                focus: true
                background: Rectangle {
                    radius: 10 * root.unit
                    color: palette_.night2
                    border.width: passwordField.activeFocus ? 2 : 1
                    border.color: passwordField.activeFocus ? palette_.gold : palette_.line
                }
                KeyNavigation.tab: signIn
                Keys.onReturnPressed: root.logIn()
                Keys.onEnterPressed: root.logIn()
            }

            Text {
                width: parent.width
                visible: keyboard.capsLock
                color: palette_.goldLight
                font.pixelSize: 15 * root.unit
                text: "Caps Lock is on"
            }

            Button {
                id: signIn
                width: parent.width
                height: 50 * root.unit
                enabled: !root.busy && userField.text.length > 0
                onClicked: root.logIn()
                Keys.onReturnPressed: root.logIn()
                Keys.onEnterPressed: root.logIn()
                contentItem: Text {
                    text: root.busy ? "Signing in…" : "Sign in"
                    color: palette_.ink
                    font.pixelSize: 18 * root.unit
                    font.weight: Font.DemiBold
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
                background: Rectangle {
                    radius: height / 2
                    opacity: signIn.enabled ? 1 : 0.7
                    border.width: signIn.activeFocus ? 2 : 0
                    border.color: palette_.cream
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: signIn.down ? palette_.goldDark : palette_.goldLight }
                        GradientStop { position: 0.4; color: palette_.gold }
                        GradientStop { position: 0.65; color: palette_.goldMid }
                        GradientStop { position: 1; color: palette_.goldDark }
                    }
                }
            }

            Text {
                id: message
                width: parent.width
                wrapMode: Text.WordWrap
                color: palette_.coral
                font.pixelSize: 15 * root.unit
                visible: text.length > 0
            }
        }
    }

    // Bottom bar: session, legal banner, power
    Item {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 72 * root.unit

        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(0.027, 0.024, 0.039, 0.82)
        }

        ComboBox {
            id: sessionBox
            anchors.left: parent.left
            anchors.leftMargin: 32 * root.unit
            anchors.verticalCenter: parent.verticalCenter
            width: 260 * root.unit
            height: 40 * root.unit
            model: sessionModel
            textRole: "name"
            currentIndex: sessionModel.lastIndex
            visible: sessionModel.rowCount() > 1
            font.pixelSize: 15 * root.unit
            contentItem: Text {
                leftPadding: 12 * root.unit
                text: sessionBox.displayText
                color: palette_.cream
                font: sessionBox.font
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
            }
            background: Rectangle {
                radius: 8 * root.unit
                color: palette_.raised
                border.color: sessionBox.activeFocus ? palette_.gold : palette_.line
            }
        }

        Text {
            anchors.centerIn: parent
            width: parent.width * 0.5
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            color: palette_.muted
            font.pixelSize: 14 * root.unit
            text: "Pizza Technologies authorised use only. Activity on this device is monitored and logged."
        }

        Row {
            anchors.right: parent.right
            anchors.rightMargin: 32 * root.unit
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8 * root.unit

            Repeater {
                model: [
                    { label: "Sleep", can: sddm.canSuspend, act: function () { sddm.suspend() } },
                    { label: "Restart", can: sddm.canReboot, act: function () { sddm.reboot() } },
                    { label: "Shut down", can: sddm.canPowerOff, act: function () { sddm.powerOff() } }
                ]
                delegate: Button {
                    id: powerButton
                    required property var modelData
                    visible: modelData.can
                    height: 40 * root.unit
                    onClicked: modelData.act()
                    contentItem: Text {
                        text: powerButton.modelData.label
                        color: palette_.cream
                        font.pixelSize: 15 * root.unit
                        leftPadding: 10 * root.unit
                        rightPadding: 10 * root.unit
                        verticalAlignment: Text.AlignVCenter
                    }
                    background: Rectangle {
                        radius: 8 * root.unit
                        color: powerButton.hovered || powerButton.activeFocus ? palette_.raised : "transparent"
                        border.color: powerButton.activeFocus ? palette_.gold : "transparent"
                    }
                }
            }
        }
    }

    Component.onCompleted: {
        if (userField.text.length > 0)
            passwordField.forceActiveFocus()
        else
            userField.forceActiveFocus()
    }
}
