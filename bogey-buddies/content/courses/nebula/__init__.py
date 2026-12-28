"""Neon Nebula: a shelf of tin space toys after the lights went out. One file per hole; light and colours are set here."""

from golfkit import course

course.tune(
    "nebula",
    # Bright for a night: ball, lane, rails and cup have to be clear at first sight, on a phone in the sun too.
    Lighting={
        "Brightness": 2.6,
        "ExposureCompensation": 0.85,
        "Ambient": "A8A4C4",
        "OutdoorAmbient": "B8B4D4",
        "ColorShift_Top": "2A1838",
    },
    ColorCorrection={"Contrast": 0.08, "Saturation": 0.0, "TintColor": "FFF8FF"},
    Bloom={"Intensity": 0.8, "Size": 28, "Threshold": 1.3},
    # Violet haze over the grey-blue lower half of the usual sky; the painted one is complete by itself.
    Atmosphere={"Haze": 1.6, "Color": "B47CFF"},
    painted={"sky": "nebula", "Atmosphere": {"Haze": 0, "Color": "3C286E"}, "Sky": {"StarCount": 0}},
    terrainColors={
        "Slate": "B7AEDC",
        "Rock": "5B4C96",
        "Basalt": "6E64A8",
        # The other moons, see dress.py.
        "Limestone": "D8AFD6",
        "Sandstone": "E0B8A4",
        "Pavement": "A3B2DE",
        "Salt": "C6CD9C",
        "Concrete": "9FC3D4",
    },
)
