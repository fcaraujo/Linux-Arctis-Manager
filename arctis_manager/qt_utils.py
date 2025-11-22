import os
import xml.etree.ElementTree as ET
from pathlib import Path

from PyQt6.QtCore import Qt
from PyQt6.QtGui import QColor, QImage, QPainter, QPalette, QPixmap
from PyQt6 import QtSvg
from PyQt6.QtWidgets import QApplication

ICON_PATH = Path(__file__).parent.joinpath('images', 'steelseries_logo.svg')


def get_icon_pixmap(path: Path = ICON_PATH, color: QPalette.ColorRole = QPalette.ColorRole.Text) -> QPixmap:
    # Check for ARCTIS_TRAY_ICON_COLOR environment variable
    # Supported values: 'auto' (default), 'light', 'dark'
    icon_color_mode = os.getenv('ARCTIS_TRAY_ICON_COLOR', 'auto').lower()

    if icon_color_mode == 'light':
        # Force light/white icon for dark backgrounds
        brush_color = QColor('#FFFFFF')
    elif icon_color_mode == 'dark':
        # Force dark/black icon for light backgrounds
        brush_color = QColor('#000000')
    else:
        # Auto mode: use Qt theme color (default behavior)
        brush_color = QApplication.palette().color(color)

    xml_tree = ET.parse(path.absolute().as_posix())
    xml_root = xml_tree.getroot()

    for path in xml_root.findall('.//{http://www.w3.org/2000/svg}path'):
        path.set('fill', brush_color.name())

    xml_str = ET.tostring(xml_root)

    svg_renderer = QtSvg.QSvgRenderer(xml_str)

    # Create the empty image
    image = QImage(64, 64, QImage.Format.Format_ARGB32_Premultiplied)
    image.fill(Qt.GlobalColor.transparent)

    # Initialize the painter
    painter = QPainter(image)
    painter.setBrush(brush_color)
    painter.setPen(Qt.PenStyle.NoPen)

    # Render the image on the QImage
    svg_renderer.render(painter)

    # Rendering end
    painter.end()

    pixmap = QPixmap.fromImage(image)

    return pixmap
