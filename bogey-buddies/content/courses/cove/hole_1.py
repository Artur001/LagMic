from golfkit import outline
from golfkit.course import hole, tune

from .machines import afloat

# Golden, but clear: less haze than the first draft, so that the sea keeps its colour up to the horizon.
tune(
    "cove",
    name="Cannonball Cove",
    tagline="Somebody left the tap running",
    Lighting={"ClockTime": 16.4, "Brightness": 3.0},
    Atmosphere={"Density": 0.2, "Haze": 0.7, "Color": "FFE2C4", "Glare": 0.4},
    Terrain={"WaterColor": "0894A0", "WaterTransparency": 0.12, "WaterReflectance": 0.06},
)


@hole("cove_1", "Land Ahoy", par=2, hint="Follow the pier onto the sand!")
def land_ahoy(h):
    pier = h.deck()
    dock = pier.lane((0, 0), width=10).straight(20).tee(4)
    isle = h.deck()
    lane = isle.lane(dock.end()).straight(4).left(44, 20).straight(13)
    isle.circle(*lane.xz(-1), 9)
    lane.cup(-2, side=2.5, dish=0.4)
    isle.patch(outline.ellipse(*lane.xz(-10, 3.4), 2.1, 3.4, lane.heading(-9)), "Sand")
    isle.rail(outline.circle(*lane.xz(-1), 11) - outline.circle(*lane.xz(-14), 8), 2)
    h.path = [(0, 0, -4), (0, 0, -20), *[tuple(lane.at(d)[:3]) for d in (4, 10, 16, 24)], tuple(lane.at(-2, 2.5)[:3])]
    back = lane.xz(-1)
    h.island(around=[isle], margin=17, hills=[(back[0] - 16, back[1] - 4, 9, 2.6)])

    h.stand("bay_lighthouse", back[0] - 17, back[1] - 5, turn=200)
    h.stand("bay_palm_a", *lane.xz(18, -11), turn=30, scale=1.15)
    h.stand("bay_palm_b", *lane.xz(-1, 13.5), turn=-20, scale=1.1)
    h.stand("bay_palm_c", *lane.xz(13, -10.5), turn=70)
    h.stand("bay_duck", *lane.xz(9, 10.5), turn=205)
    h.stand("bay_sandcastle", *lane.xz(23, 11.5), turn=150)
    h.stand("number_sign_1", *lane.xz(5, 8), turn=170)
    for x, z in ((-7.4, -17), (7.4, -9)):
        afloat(h, "bay_mooring", x, z, turn=40 * x)
    afloat(h, "bay_ship", 38, -92, turn=70, scale=3.4)
    afloat(h, "bay_buoy", -15, -9)
    afloat(h, "bay_buoy", 19, -14, scale=0.8)
    afloat(h, "bay_paper_boat", -23, -22, turn=50, scale=1.2, tint="F8E7C2")
    afloat(h, "bay_gull", 13, -3, turn=150)
    h.scatter(["bay_shell_a", "bay_shell_b", "bay_starfish"], 9, clumps=4, scale=(0.6, 1.0), keep_off=2)
    h.scatter("bay_driftwood", 2, scale=(0.8, 1.0))
    h.sound("bay", (0, 0, -20), range=90)
