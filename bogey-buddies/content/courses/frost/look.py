"""Light and names of Frosty Hollow: a low sun just after breakfast, blue shadows, warm windows."""

from golfkit.course import tune

tune(
    "frost",
    tagline="Breakfast time in a snow globe",
    Lighting={
        "ClockTime": 9.5,
        "GeographicLatitude": 38,
        "Brightness": 2.55,
        "ExposureCompensation": -0.16,
        "Ambient": "4A5A84",
        "OutdoorAmbient": "61779F",
        "ColorShift_Top": "33200A",
    },
    Atmosphere={"Density": 0.3, "Color": "C3DBF8", "Decay": "D5DDF2", "Haze": 1.0, "Glare": 0.5},
    ColorCorrection={"Contrast": 0.12, "Saturation": 0.14, "TintColor": "FFF9F2"},
    # The pink morning, its air and its clouds are in the paint (textures/skies.py).
    painted={
        "sky": "frost",
        "Lighting": {"EnvironmentDiffuseScale": 0.5, "OutdoorAmbient": "C2DCFB"},
        "Atmosphere": {"Density": 0.24, "Offset": 0, "Haze": 0, "Glare": 0},
        "Clouds": {"Enabled": False},
        "Sky": {"SunAngularSize": 0},
    },
)
