/* Kestrel OS installer slideshow (D-25). Based on the Calamares/Debian
 * example (GPL-3.0-or-later, Teo Mrnjavac, Jonathan Carter). */
import QtQuick 2.0;
import calamares.slideshow 1.0;

Presentation
{
    id: presentation
    Slide {
        Image {
            source: "slide1.png"
            width: 467; height: 280
            fillMode: Image.PreserveAspectFit
            anchors.centerIn: parent
        }
    }
}
