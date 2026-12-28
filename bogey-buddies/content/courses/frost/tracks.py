"""The two tracks only Frosty Hollow has: a half-pipe of ice and a knitted scarf. Both are drawn with fewer
cross-sections than the kit's own, because they are long."""

import dataclasses

import numpy as np
from golfkit import rails, track
from golfkit.parts import Paint
from golfkit.surface import beam_part


def _roll(color, x0=0.0, x1=1.0):
    """The profile of a thick round edge."""
    return rails.Layer(rails.beam_outline(x0, x1, -rails.SINK, rails.TOP, 0.42), color=color, vary=0.015, gap=0.01)


def _nothing():
    return rails.Ornament([], [])


# Two more kinds of rail: the rolled edge of a scarf, and a plain bank of snow for holes with many lanes.
rails.STYLES["knit"] = rails.RailStyle(
    layers=(_roll("F6EEDF"),),
    blocks=(),  # Scarf draws them itself, with fewer pieces
    ornament=_nothing,
    beam=5.0,
)
rails.STYLES["snow"] = rails.RailStyle(
    layers=(dataclasses.replace(_roll("F4F8FF"), wave=0.05, look="painted"),),
    blocks=((0, 1.0, -rails.SINK, rails.TOP, "F4F8FF", "Snow"),),
    ornament=_nothing,
    height=1.3,
    beam=9.0,
)


class IcePipe(track.HalfPipe):
    """A half-pipe the ball hardly slows down in."""

    surface = "Ice"
    felt = False

    def __init__(self, h, start, radius=4.0):
        super().__init__(h, start, radius, 88.0)
        self.count = 10
        self.colors = track.Colors(("A9DDF5", "C9ECFB"), "5E9CC4", "F4F8FF", "D6F0FF", "Ice")

    def _marks(self, more=(), turn=11.0):
        return super()._marks(more, max(turn, 11.0))

    def _parts(self):
        """The kit draws an outer shell too; here the ice is thick enough to be seen from both sides."""
        marks = self._plain_marks()
        st, section = self.stations(marks), self.section(marks)
        section = section[:, track._every_second(section.shape[1])]
        paints = [Paint(color, "Ice") for color in self.colors.tones]
        parts = track._facet_parts(st, section, lambda k, i: paints[k % 2], 0.4)
        self.hole.scenery("track_felt", parts=parts)
        rim = Paint(self.colors.rim, "Snow")
        for k in (0, -1):
            path = st.points(section[:, k][:, None])[:, 0]
            self.hole.scenery("track_rim", parts=track._ring_parts(path, 0.7, rim, False))

    def _coarse_marks(self, turn=28.0, more=()):
        return super()._coarse_marks(turn, more)


class Scarf(track.Bridge):
    """A lane in the air, knitted in stripes."""

    def __init__(self, h, start, width=6.0, felt=("D43C50", "F6EEDF"), rail_height=1.6, material="Fabric", facet=13.0):
        super().__init__(h, start, width, rail_height, rails_="knit")
        self.kind = dataclasses.replace(self.kind, felt=felt, body=("fabric", felt[0], felt[0], material))
        self.material, self.facet = material, facet

    def _marks(self, more=(), turn=12.0):
        return super()._marks(more, max(turn, self.facet))

    def _parts(self):
        """One thick slab after the other, in turns red and white."""
        marks = self._coarse_marks(2.3 * self.facet)
        st = self.stations(marks)
        half = self._halves(marks) + 0.9
        slab = np.stack([np.column_stack([t * half, np.zeros(len(st))]) for t in (-1, 1)], axis=1)
        paints = [Paint(color, self.material) for color in self.kind.felt]
        self.hole.scenery("track_felt", parts=track._facet_parts(st, slab, lambda k, i: paints[k % 2], 1.2, loose=0.45))
        edge = Paint("F6EEDF", self.material)
        parts = []
        for sign in (-1, 1):
            foot = st.middle + st.right * sign * (half - 0.45)[:, None]
            for i in range(len(st) - 1):
                tall = (-0.4, self.rail_height + 0.01 * (i % 2))
                parts.append(beam_part(foot[i], foot[i + 1], st.right[i], st.up[i], (-0.45, 0.45), tall, edge, 0.1, 0.1))
        self.hole.scenery("rail", parts=parts)
