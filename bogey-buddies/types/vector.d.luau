-- Inside Roblox `vector` and Vector3 are the same type; the stock definitions treat them as two.
-- Used only by the type checker (tools/check.sh), never at run time.
declare vector: {
	create: (x: number, y: number, z: number?) -> Vector3,
	magnitude: (Vector3) -> number,
	normalize: (Vector3) -> Vector3,
	cross: (Vector3, Vector3) -> Vector3,
	dot: (Vector3, Vector3) -> number,
	angle: (Vector3, Vector3, Vector3?) -> number,
	floor: (Vector3) -> Vector3,
	ceil: (Vector3) -> Vector3,
	abs: (Vector3) -> Vector3,
	sign: (Vector3) -> Vector3,
	clamp: (Vector3, Vector3, Vector3) -> Vector3,
	lerp: (Vector3, Vector3, number) -> Vector3,
	max: (Vector3, ...Vector3) -> Vector3,
	min: (Vector3, ...Vector3) -> Vector3,
	zero: Vector3,
	one: Vector3,
}
