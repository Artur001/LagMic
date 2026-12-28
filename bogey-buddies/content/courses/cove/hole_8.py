from golfkit import gadgets, outline, track
from golfkit.course import hole

SOAP = ("FFB3C7", "FFC6D5")


@hole("cove_8", "Slippery When Wet", par=4, hint="Soap is slippery. The long walk is not.")
def slippery_when_wet(h):
    dock = h.deck()
    dock.rect(0, -7, 14, 18)
    dock.tee(0, -3)
    dock.open(outline.rect(0, -16, 5.6, 3))
    walk = dock.lane((5, 0, -6), heading=-90, width=8).straight(5).left(90, 10).straight(52).left(90, 11)
    soap_a = h.deck(felt=SOAP, surface="Ice", corner=2.5)
    soap_a.rect(0, -39, 10, 11)
    soap_a.open(outline.rect(0, -33.5, 5.6, 2))
    link = soap_a.lane((-3, 0, -43), width=4.6).straight(4)
    soap_b = h.deck(felt=("BFE8D0", "D2F2DE"), surface="Ice", corner=2.5)
    b = soap_b.lane(link.end()).straight(3)
    soap_b.rect(0, -54, 11, 11)
    soap_b.open(outline.rect(1.5, -59.6, 5.6, 2))
    green = h.deck()
    green.circle(1.5, -88, 9.5)
    green.rect(1.5, -80, 12, 8)
    green.open(outline.rect(1.5, -76, 5.6, 2))
    green.cup(0, -90, dish=0.4)
    green.lane(walk.end()).to((3, 0, -86))
    gadgets.raft(h, (0, 0, -19.2, 0, 0, 0), (0, 0, -30.2, 0, 0, 0), period=8)
    gadgets.raft(h, (1.5, 0, -62.8, 0, 0, 0), (1.5, 0, -72.8, 0, 0, 0), period=8, phase=0.5)
    h.path = [(0, 0, -3), (0, 0, -20), (0, 0, -36), (-3, 0, -44), (0, 0, -54), (1.5, 0, -62), (1.5, 0, -80), (0, 0, -90)]
    h.island(around=[green], margin=13)
