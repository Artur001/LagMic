"""Clover Hills, the first world: a toy farm on a play mat that winds itself up every morning. One file for each hole;
`farm.py` has the scenery they share."""

from golfkit.course import tune

from . import h1_welcome, h2_hay, h3_mill, h4_toadstools, h5_brook, h6_ducks, h7_loft, h8_three_mills, h9_cow

# The sewn-on patches of the meadow are a sunny green, also in Roblox terrain.
tune("clover", terrainColors={"Grass": "4A9440", "LeafyGrass": "86A53E"})
