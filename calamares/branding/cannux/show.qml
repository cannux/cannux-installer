/* SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Shown while Cannux installs. Each slide is in English and French.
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

    Slide {
        Image {
            id: tuque
            source: "welcome.png"
            width: 200; height: 200
            fillMode: Image.PreserveAspectFit
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: 20
        }
        Text {
            anchors.top: tuque.bottom
            anchors.topMargin: 20
            width: presentation.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: "<h2>Welcome to Cannux</h2>"
                + "A sovereign Canadian Linux distribution, built on Debian.<br/><br/>"
                + "<h2>Bienvenue dans Cannux</h2>"
                + "Une distribution Linux canadienne souveraine, fondée sur Debian."
        }
    }

    Slide {
        Text {
            anchors.centerIn: parent
            width: presentation.width * 0.85
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: "<h2>Canadian by default</h2>"
                + "Official time from the National Research Council, and CIRA Canadian Shield for DNS.<br/><br/>"
                + "<h2>Canadien par défaut</h2>"
                + "L'heure officielle du Conseil national de recherches, et le Bouclier canadien de l'ACEI pour le DNS."
        }
    }

    Slide {
        Text {
            anchors.centerIn: parent
            width: presentation.width * 0.85
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: "<h2>Safe out of the box</h2>"
                + "Security updates install themselves, and a firewall blocks connections nothing asked for.<br/><br/>"
                + "<h2>Sûr dès l'installation</h2>"
                + "Les mises à jour de sécurité s'installent d'elles-mêmes, et un pare-feu bloque les connexions non sollicitées."
        }
    }

    Slide {
        Text {
            anchors.centerIn: parent
            width: presentation.width * 0.85
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: "<h2>Built in the open</h2>"
                + "Every package is built reproducibly from public code, and every decision is public. Join in at cannux.ca.<br/><br/>"
                + "<h2>Construit au grand jour</h2>"
                + "Chaque paquet est compilé de façon reproductible à partir de code public, et chaque décision est publique. Participez sur cannux.ca."
        }
    }

    function onActivate() {
        presentation.currentSlide = 0;
    }

    function onLeave() {
    }
}
