--!strict
--[[
	The looks of holes and props as they stand in the content files (docs/CONTENT_FORMAT.md explains every field).
	The tables come straight out of ModuleScripts and everybody shares them, so nobody may change one.
]]

export type Frame = { number } -- x, y, z and three angles in degrees

export type Mover = {
	kind: string,
	pivot: { number },
	axis: { number },
	period: number,
	amount: number?,
	phase: number?,
	dwell: number?,
}

export type Piece = {
	name: string,
	mesh: string?,
	look: string,
	color: string?,
	at: Frame?,
	mover: number?,
	decor: number?,
	tint: boolean?,
	parts: { { any } }?, -- shape letter, frame, size, number of the paint
}

export type Light = {
	at: { number },
	color: string,
	range: number,
	brightness: number,
	mover: number?,
	decor: number?,
}

export type Effect = {
	at: Frame,
	effect: string,
	scale: number?,
	color: string?,
	mover: number?,
	decor: number?,
}

export type Sound = { at: { number }, sound: string, range: number, mover: number?, decor: number? }

export type Placement = {
	prop: string,
	at: Frame,
	scale: number?,
	mover: number?,
	decor: number?,
	tint: string?,
	detail: boolean?,
}

-- What holes and props have in common.
export type Art = {
	paints: { { any } }?, -- "RRGGBB", material, transparency?, reflectance?
	movers: { Mover }?,
	pieces: { Piece }?,
	lights: { Light }?,
	effects: { Effect }?,
	sounds: { Sound }?,
	props: { Placement }?, -- holes only
}

export type Terrain = {
	x0: number,
	z0: number,
	nx: number,
	nz: number,
	top: { number },
	under: { number }?,
	mats: { string },
	mat: { number },
	water: number?,
	sea: boolean?,
}

export type Look = {
	texture: string?,
	material: string,
	studs: number?,
	transparency: number?,
	reflectance: number?,
}

return {}
