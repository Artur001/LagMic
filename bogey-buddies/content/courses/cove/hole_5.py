from golfkit import gadgets, outline
from golfkit.course import hole

from .machines import afloat, bathroom, ferry


@hole("cove_5", "Sponge Ferry", par=3, hint="Hop on the sponge and enjoy the ride.")
def sponge_ferry(h):
    dock = h.deck()
    dock.rect(0, -8, 15, 18)
    dock.tee(-1, -3)
    dock.open(outline.rect(0, -17, 5.8, 3))
    reef = dock.lane((-5, 0, -5), heading=90, width=7).straight(5).right(90, 10).straight(6.6).right(40, 12).left(40, 12).right(90, 8)
    dock.patch(reef.stretch(15, 20), "Sand")
    for d in (27, 47):
        dock.cut(outline.circle(*reef.xz(d), 1.1))
    dock.rail(outline.circle(-22, -33, 15), 2.4)
    # For sharp eyes: a slit in the front rail leads to a golden cannon that knows where the cup is.
    dock.rect(5.9, -18, 2.1, 3)
    dock.rect(8, -22.5, 7, 8)
    far = h.deck()
    far.rect(0, -45, 12, 12)
    far.open(outline.rect(0, -39, 5.8, 3))
    lane = far.lane((0, 0, -46), width=9.5).straight(9).right(50, 14).straight(9)
    green = lane.xz(-1)
    far.circle(*green, 9)
    lane.cup(-2.5, side=-1)
    cup = lane.xz(-2.5)
    gadgets.cannon(h, dock.at(8, -23.5), target=(cup[0] - 0.29, 0, cup[1] + 7.77), angle=55, mark=False, tint="FFC83D")
    far.lane(reef.end(), width=7).straight(2)
    ferry(h, (0, 0, -20.2, 0, 0, 0), (0, 0, -35.8, 0, 0, 0))
    # The way for bots and the camera is the reef; the sponge is for those who can wait for it.
    h.path = [(-1, 0, -3), (-5, 0, -5), *[tuple(reef.at(d)[:3]) for d in range(4, 56, 5)], (0, 0, -47), *[tuple(lane.at(d)[:3]) for d in (9, 16, 22)], tuple(lane.at(-2.5)[:3])]
    h.island(around=[far], margin=15)

    h.stand("bay_palm_a", green[0] + 12, green[1] - 5, turn=170, scale=1.1)
    h.stand("bay_palm_c", green[0] + 8.5, green[1] - 9.5, turn=40)
    h.stand("bay_duck", -10.5, -58, turn=200)
    h.stand("bay_bubbles", -9, -52.5, scale=0.9)
    afloat(h, "bay_bubbles", 14.5, -31, scale=1.2)
    afloat(h, "bay_bubbles", -8.6, -21, scale=0.9, turn=120)
    afloat(h, "bay_tap", 33, -44, turn=95, scale=2.2, up=-1)
    h.place("bay_stream", (19.8, h.land.water + 16.2, -42.8, 0, 0, 0), scale=1.85, solid=False)
    for x, z, name, scale in ((-26.5, -14, "bay_coral_a", 1.3), (-27.5, -21, "bay_coral_b", 1.3), (-24, -30, "bay_coral_a", 1.1), (-13, -26, "bay_coral_b", 1.1)):
        afloat(h, name, x, z, turn=40 * x, scale=scale, up=0.1)
    afloat(h, "bay_mooring", 10.2, -12)
    afloat(h, "bay_paper_boat", 24, -18, turn=-35, scale=1.1)
    h.scatter(["bay_shell_a", "bay_starfish", "bay_shell_b"], 6, clumps=3, scale=(0.6, 1.0))
    h.effect("bubbles", (14.5, 1, -31))
    bathroom(h, (0, -35), ("bay_duck", 23, -30), ("bay_towel", 2))
    h.sound("bay", (0, 0, -30), range=90)
    h.sound("water_flow", (24, 0, -45), range=45)
