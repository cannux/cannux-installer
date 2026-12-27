/* SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Shown while Cannux installs, in the language chosen on the installer's first page.
 *
 * The text is written in English and marked with qsTr(). The French is in lang/calamares-cannux_fr.ts,
 * compiled to lang/calamares-cannux_fr.qm when the package is built, and Calamares loads it from
 * there. When you change or add text here, update the .ts file too: tests/check-config.py fails if
 * a string has no French translation.
 */
import QtQuick 2.0;
import calamares.slideshow 1.0;

Presentation
{
    id: presentation

    Timer {
        id: advanceTimer
        interval: 20000
        running: presentation.activatedInCalamares
        repeat: true
        onTriggered: presentation.goToNextSlide()
    }

    // One slide: a heading and a paragraph, with an optional picture above them.
    component TextSlide: Slide {
        property string heading
        property string body
        property string picture: ""

        Image {
            id: slidePicture
            visible: source != ""
            source: parent.picture
            width: 200; height: visible ? 200 : 0
            fillMode: Image.PreserveAspectFit
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: visible ? 20 : 0
        }
        Text {
            anchors.top: slidePicture.visible ? slidePicture.bottom : undefined
            anchors.topMargin: 20
            anchors.verticalCenter: slidePicture.visible ? undefined : parent.verticalCenter
            anchors.horizontalCenter: parent.horizontalCenter
            width: presentation.width * 0.85
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            textFormat: Text.StyledText
            text: "<h2>" + parent.heading + "</h2>" + parent.body
        }
    }

    TextSlide {
        picture: "welcome.png"
        heading: qsTr("Welcome to Cannux")
        body: qsTr("A sovereign Canadian Linux distribution, based on Debian.")
    }

    TextSlide {
        heading: qsTr("Canadian by default")
        body: qsTr("Official time from the National Research Council, and CIRA Canadian Shield for DNS.")
    }

    TextSlide {
        heading: qsTr("Safe out of the box")
        body: qsTr("Security updates install themselves, a firewall blocks connections nothing asked for, and the kernel is hardened.")
    }

    TextSlide {
        heading: qsTr("Built in the open")
        body: qsTr("Cannux's own packages are built reproducibly from public code, and every decision is made in public. Join in at cannux.ca.")
    }

    function onActivate() {
        presentation.currentSlide = 0;
    }

    function onLeave() {
    }
}
