// Roblox's small value types as native userdata: Vector2, CFrame, Color3, UDim, UDim2, Rect, Ray, Random, plus the
// members of Vector3 (which is Luau's own `vector` type).
//
// They live in C++ for two reasons: `typeof(value)` and `type(value)` answer exactly like Roblox without tricks, and
// components are 32-bit floats as in the real engine. Rarely used types are written in Luau (lib/engine/core/datatypes.luau).
//
// Property and method names are mapped to small numbers ("atoms") once per string, so a lookup is a switch.

#include "datatypes.h"

#include "lualib.h"

#include <algorithm>
#include <cfloat>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <string>
#include <string_view>
#include <unordered_map>

namespace
{

enum Tag
{
	TagVector3 = 0, // no userdata uses this tag; it only selects the method table
	TagVector2,
	TagCFrame,
	TagColor3,
	TagUDim,
	TagUDim2,
	TagRect,
	TagRay,
	TagRandom,
	TagCount
};

const char* const kTypeNames[TagCount] = {"Vector3", "Vector2", "CFrame", "Color3", "UDim", "UDim2", "Rect", "Ray", "Random"};

#define ATOMS(X) \
	X(X) X(Y) X(Z) X(x) X(y) X(z) X(Magnitude) X(magnitude) X(Unit) X(unit) X(Position) X(p) X(Rotation) X(LookVector) X(lookVector) \
	X(RightVector) X(rightVector) X(UpVector) X(upVector) X(XVector) X(YVector) X(ZVector) X(R) X(G) X(B) X(r) X(g) X(b) X(Scale) X(Offset) \
	X(Width) X(Height) X(Min) X(Max) X(Origin) X(Direction) X(Abs) X(Ceil) X(Floor) X(Sign) X(Cross) X(Angle) X(Dot) X(FuzzyEq) X(isClose) \
	X(Lerp) X(lerp) X(Inverse) X(inverse) X(Orthonormalize) X(ToWorldSpace) X(toWorldSpace) X(ToObjectSpace) X(toObjectSpace) \
	X(PointToWorldSpace) X(pointToWorldSpace) X(PointToObjectSpace) X(pointToObjectSpace) X(VectorToWorldSpace) X(vectorToWorldSpace) \
	X(VectorToObjectSpace) X(vectorToObjectSpace) X(GetComponents) X(components) X(ToEulerAngles) X(toEulerAngles) X(ToEulerAnglesXYZ) \
	X(toEulerAnglesXYZ) X(ToEulerAnglesYXZ) X(toEulerAnglesYXZ) X(ToOrientation) X(toOrientation) X(ToAxisAngle) X(toAxisAngle) \
	X(AngleBetween) X(ToHSV) X(ToHex) X(GetLuminance) X(GetContrastRatio) X(GetContrastingColor) X(ClosestPoint) X(Distance) \
	X(NextInteger) X(NextNumber) X(NextUnitVector) X(Shuffle) X(Clone)

enum Atom : int16_t
{
#define X(name) Atom_##name,
	ATOMS(X)
#undef X
		AtomCount
};

int16_t atomOf(lua_State*, const char* s, size_t length)
{
	static const std::unordered_map<std::string_view, int16_t> atoms = {
#define X(name) {#name, Atom_##name},
		ATOMS(X)
#undef X
	};
	auto found = atoms.find(std::string_view(s, length));
	return found == atoms.end() ? int16_t(-1) : found->second;
}

lua_CFunction gMethods[TagCount][AtomCount];

struct Vec2
{
	float x, y;
};
struct Vec3
{
	float x, y, z;
};
struct Frame
{
	float p[3];
	float r[3][3]; // rows; the columns are the right, up and back vectors
};
struct Color
{
	float r, g, b;
};
struct Dim
{
	float scale;
	int offset;
};
struct Dim2
{
	Dim x, y;
};
struct Box
{
	Vec2 min, max;
};
struct RayData
{
	Vec3 origin, direction;
};
struct RandomState
{
	uint64_t state;
};

// ---------------------------------------------------------------- stack helpers

template<typename T>
T* push(lua_State* L, Tag tag)
{
	return static_cast<T*>(lua_newuserdatataggedwithmetatable(L, sizeof(T), tag));
}

template<typename T>
T* check(lua_State* L, int index, Tag tag)
{
	void* data = lua_touserdatatagged(L, index, tag);
	if (!data)
		luaL_typeerrorL(L, index, kTypeNames[tag]);
	return static_cast<T*>(data);
}

Vec3 checkVec3(lua_State* L, int index)
{
	const float* v = luaL_checkvector(L, index);
	return {v[0], v[1], v[2]};
}

void pushVec3(lua_State* L, const Vec3& v)
{
	lua_pushvector(L, v.x, v.y, v.z);
}

float optFloat(lua_State* L, int index, double fallback)
{
	return float(luaL_optnumber(L, index, fallback));
}

void pushVec2(lua_State* L, float x, float y)
{
	*push<Vec2>(L, TagVector2) = {x, y};
}

void pushDim(lua_State* L, const Dim& d)
{
	*push<Dim>(L, TagUDim) = d;
}

int toOffset(double value)
{
	return int(value); // toward zero, like the engine's conversion of a double to int
}

// The Name of an EnumItem argument, or null when the argument was left out.
const char* enumName(lua_State* L, int index)
{
	if (lua_isnoneornil(L, index))
		return nullptr;
	if (lua_isstring(L, index))
		return lua_tostring(L, index);
	if (lua_isuserdata(L, index))
	{
		lua_getfield(L, index, "Name");
		const char* name = lua_tostring(L, -1);
		lua_pop(L, 1); // the item itself keeps the string alive
		if (name)
			return name;
	}
	luaL_typeerrorL(L, index, "EnumItem");
}

// ---------------------------------------------------------------- vector maths

Vec3 add(const Vec3& a, const Vec3& b)
{
	return {a.x + b.x, a.y + b.y, a.z + b.z};
}
Vec3 sub(const Vec3& a, const Vec3& b)
{
	return {a.x - b.x, a.y - b.y, a.z - b.z};
}
Vec3 scale(const Vec3& a, float s)
{
	return {a.x * s, a.y * s, a.z * s};
}
float dot(const Vec3& a, const Vec3& b)
{
	return a.x * b.x + a.y * b.y + a.z * b.z;
}
Vec3 cross(const Vec3& a, const Vec3& b)
{
	return {a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x};
}
float length(const Vec3& a)
{
	return std::sqrt(dot(a, a));
}
Vec3 unit(const Vec3& a)
{
	return scale(a, 1.0f / length(a));
}

Frame identityFrame()
{
	return {{0, 0, 0}, {{1, 0, 0}, {0, 1, 0}, {0, 0, 1}}};
}

Frame fromColumns(const Vec3& p, const Vec3& x, const Vec3& y, const Vec3& z)
{
	return {{p.x, p.y, p.z}, {{x.x, y.x, z.x}, {x.y, y.y, z.y}, {x.z, y.z, z.z}}};
}

Vec3 column(const Frame& f, int i)
{
	return {f.r[0][i], f.r[1][i], f.r[2][i]};
}

Vec3 rotate(const Frame& f, const Vec3& v)
{
	return {f.r[0][0] * v.x + f.r[0][1] * v.y + f.r[0][2] * v.z, f.r[1][0] * v.x + f.r[1][1] * v.y + f.r[1][2] * v.z,
		f.r[2][0] * v.x + f.r[2][1] * v.y + f.r[2][2] * v.z};
}

Vec3 unrotate(const Frame& f, const Vec3& v)
{
	return {f.r[0][0] * v.x + f.r[1][0] * v.y + f.r[2][0] * v.z, f.r[0][1] * v.x + f.r[1][1] * v.y + f.r[2][1] * v.z,
		f.r[0][2] * v.x + f.r[1][2] * v.y + f.r[2][2] * v.z};
}

Vec3 position(const Frame& f)
{
	return {f.p[0], f.p[1], f.p[2]};
}

void setPosition(Frame& f, const Vec3& v)
{
	f.p[0] = v.x;
	f.p[1] = v.y;
	f.p[2] = v.z;
}

Frame multiply(const Frame& a, const Frame& b)
{
	Frame out;
	for (int i = 0; i < 3; ++i)
		for (int j = 0; j < 3; ++j)
			out.r[i][j] = a.r[i][0] * b.r[0][j] + a.r[i][1] * b.r[1][j] + a.r[i][2] * b.r[2][j];
	setPosition(out, add(rotate(a, position(b)), position(a)));
	return out;
}

Frame inverse(const Frame& f)
{
	Frame out;
	for (int i = 0; i < 3; ++i)
		for (int j = 0; j < 3; ++j)
			out.r[i][j] = f.r[j][i];
	setPosition(out, rotate(out, scale(position(f), -1)));
	return out;
}

Frame lookAlong(const Vec3& at, const Vec3& direction, Vec3 up)
{
	float size = length(direction);
	if (!(size > 0))
	{
		Frame out = identityFrame();
		setPosition(out, at);
		return out;
	}
	Vec3 back = scale(direction, -1 / size);
	Vec3 right = cross(up, back);
	if (!(length(right) > 1e-6f * length(up)))
	{
		// Looking straight along `up`: any roll is valid, take the one closest to the world axes.
		up = std::fabs(back.x) > 0.9f ? Vec3{0, 1, 0} : Vec3{1, 0, 0};
		right = std::fabs(back.y) > 0.9f ? Vec3{0, 0, back.y > 0 ? -1.0f : 1.0f} : cross(up, back);
	}
	right = unit(right);
	return fromColumns(at, right, cross(back, right), back);
}

Frame fromAxisAngle(const Vec3& axis, double angle)
{
	float size = length(axis);
	if (!(size > 0))
		return identityFrame();
	double x = axis.x / size, y = axis.y / size, z = axis.z / size;
	double c = std::cos(angle), s = std::sin(angle), t = 1 - c;
	return {{0, 0, 0}, {{float(t * x * x + c), float(t * x * y - s * z), float(t * x * z + s * y)},
						   {float(t * x * y + s * z), float(t * y * y + c), float(t * y * z - s * x)},
						   {float(t * x * z - s * y), float(t * y * z + s * x), float(t * z * z + c)}}};
}

struct Quaternion
{
	double x, y, z, w;
};

Quaternion toQuaternion(const Frame& f)
{
	double m00 = f.r[0][0], m11 = f.r[1][1], m22 = f.r[2][2];
	double trace = m00 + m11 + m22;
	Quaternion q;
	if (trace > 0)
	{
		double s = std::sqrt(trace + 1) * 2;
		q = {(f.r[2][1] - f.r[1][2]) / s, (f.r[0][2] - f.r[2][0]) / s, (f.r[1][0] - f.r[0][1]) / s, s / 4};
	}
	else if (m00 > m11 && m00 > m22)
	{
		double s = std::sqrt(1 + m00 - m11 - m22) * 2;
		q = {s / 4, (f.r[0][1] + f.r[1][0]) / s, (f.r[0][2] + f.r[2][0]) / s, (f.r[2][1] - f.r[1][2]) / s};
	}
	else if (m11 > m22)
	{
		double s = std::sqrt(1 + m11 - m00 - m22) * 2;
		q = {(f.r[0][1] + f.r[1][0]) / s, s / 4, (f.r[1][2] + f.r[2][1]) / s, (f.r[0][2] - f.r[2][0]) / s};
	}
	else
	{
		double s = std::sqrt(1 + m22 - m00 - m11) * 2;
		q = {(f.r[0][2] + f.r[2][0]) / s, (f.r[1][2] + f.r[2][1]) / s, s / 4, (f.r[1][0] - f.r[0][1]) / s};
	}
	double size = std::sqrt(q.x * q.x + q.y * q.y + q.z * q.z + q.w * q.w);
	return {q.x / size, q.y / size, q.z / size, q.w / size};
}

Frame fromQuaternion(const Quaternion& q)
{
	double size = std::sqrt(q.x * q.x + q.y * q.y + q.z * q.z + q.w * q.w);
	double x = q.x / size, y = q.y / size, z = q.z / size, w = q.w / size;
	return {{0, 0, 0}, {{float(1 - 2 * (y * y + z * z)), float(2 * (x * y - z * w)), float(2 * (x * z + y * w))},
						   {float(2 * (x * y + z * w)), float(1 - 2 * (x * x + z * z)), float(2 * (y * z - x * w))},
						   {float(2 * (x * z - y * w)), float(2 * (y * z + x * w)), float(1 - 2 * (x * x + y * y))}}};
}

double angleBetween(const Frame& a, const Frame& b)
{
	Quaternion p = toQuaternion(a), q = toQuaternion(b);
	double d = std::fabs(p.x * q.x + p.y * q.y + p.z * q.z + p.w * q.w);
	return 2 * std::acos(std::min(1.0, d));
}

// ---------------------------------------------------------------- Euler angles in any order

// "XYZ" means R = Rx * Ry * Rz.
bool parseOrder(const char* name, int order[3])
{
	if (!name)
		name = "XYZ";
	if (std::strlen(name) != 3)
		return false;
	bool seen[3] = {};
	for (int i = 0; i < 3; ++i)
	{
		order[i] = name[i] - 'X';
		if (order[i] < 0 || order[i] > 2 || seen[order[i]])
			return false;
		seen[order[i]] = true;
	}
	return true;
}

Frame fromEuler(const double angles[3], const int order[3])
{
	Frame out = identityFrame();
	for (int i = 0; i < 3; ++i)
	{
		int axis = order[i];
		out = multiply(out, fromAxisAngle({axis == 0 ? 1.0f : 0, axis == 1 ? 1.0f : 0, axis == 2 ? 1.0f : 0}, angles[axis]));
	}
	return out;
}

void toEuler(const Frame& f, const int order[3], double angles[3])
{
	int i = order[0], j = order[1], k = order[2];
	double sign = (j - i + 3) % 3 == 1 ? 1 : -1;
	double s = std::clamp(sign * f.r[i][k], -1.0, 1.0);
	angles[j] = std::asin(s);
	if (std::fabs(s) < 0.9999999)
	{
		angles[i] = std::atan2(-sign * f.r[j][k], double(f.r[k][k]));
		angles[k] = std::atan2(-sign * f.r[i][j], double(f.r[i][i]));
	}
	else
	{
		angles[i] = std::atan2(sign * f.r[k][j], double(f.r[j][j]));
		angles[k] = 0;
	}
}

// ---------------------------------------------------------------- reading properties

bool pushField(lua_State* L, int tag, const void* data, int atom)
{
	switch (tag)
	{
	case TagVector2:
	{
		const Vec2& v = *static_cast<const Vec2*>(data);
		switch (atom)
		{
		case Atom_X:
		case Atom_x: lua_pushnumber(L, v.x); return true;
		case Atom_Y:
		case Atom_y: lua_pushnumber(L, v.y); return true;
		case Atom_Magnitude:
		case Atom_magnitude: lua_pushnumber(L, std::sqrt(v.x * v.x + v.y * v.y)); return true;
		case Atom_Unit:
		case Atom_unit:
		{
			float size = std::sqrt(v.x * v.x + v.y * v.y);
			pushVec2(L, v.x / size, v.y / size);
			return true;
		}
		}
		return false;
	}
	case TagCFrame:
	{
		const Frame& f = *static_cast<const Frame*>(data);
		switch (atom)
		{
		case Atom_Position:
		case Atom_p: pushVec3(L, position(f)); return true;
		case Atom_X:
		case Atom_x: lua_pushnumber(L, f.p[0]); return true;
		case Atom_Y:
		case Atom_y: lua_pushnumber(L, f.p[1]); return true;
		case Atom_Z:
		case Atom_z: lua_pushnumber(L, f.p[2]); return true;
		case Atom_LookVector:
		case Atom_lookVector: pushVec3(L, scale(column(f, 2), -1)); return true;
		case Atom_RightVector:
		case Atom_rightVector:
		case Atom_XVector: pushVec3(L, column(f, 0)); return true;
		case Atom_UpVector:
		case Atom_upVector:
		case Atom_YVector: pushVec3(L, column(f, 1)); return true;
		case Atom_ZVector: pushVec3(L, column(f, 2)); return true;
		case Atom_Rotation:
		{
			Frame out = f;
			setPosition(out, {0, 0, 0});
			*push<Frame>(L, TagCFrame) = out;
			return true;
		}
		}
		return false;
	}
	case TagColor3:
	{
		const Color& c = *static_cast<const Color*>(data);
		switch (atom)
		{
		case Atom_R:
		case Atom_r: lua_pushnumber(L, c.r); return true;
		case Atom_G:
		case Atom_g: lua_pushnumber(L, c.g); return true;
		case Atom_B:
		case Atom_b: lua_pushnumber(L, c.b); return true;
		}
		return false;
	}
	case TagUDim:
	{
		const Dim& d = *static_cast<const Dim*>(data);
		if (atom == Atom_Scale)
			return lua_pushnumber(L, d.scale), true;
		if (atom == Atom_Offset)
			return lua_pushinteger(L, d.offset), true;
		return false;
	}
	case TagUDim2:
	{
		const Dim2& d = *static_cast<const Dim2*>(data);
		if (atom == Atom_X || atom == Atom_Width)
			return pushDim(L, d.x), true;
		if (atom == Atom_Y || atom == Atom_Height)
			return pushDim(L, d.y), true;
		return false;
	}
	case TagRect:
	{
		const Box& b = *static_cast<const Box*>(data);
		switch (atom)
		{
		case Atom_Min: pushVec2(L, b.min.x, b.min.y); return true;
		case Atom_Max: pushVec2(L, b.max.x, b.max.y); return true;
		case Atom_Width: lua_pushnumber(L, b.max.x - b.min.x); return true;
		case Atom_Height: lua_pushnumber(L, b.max.y - b.min.y); return true;
		}
		return false;
	}
	case TagRay:
	{
		const RayData& r = *static_cast<const RayData*>(data);
		switch (atom)
		{
		case Atom_Origin: pushVec3(L, r.origin); return true;
		case Atom_Direction: pushVec3(L, r.direction); return true;
		case Atom_Unit:
		case Atom_unit: *push<RayData>(L, TagRay) = {r.origin, unit(r.direction)}; return true;
		}
		return false;
	}
	}
	return false;
}

int valueIndex(lua_State* L)
{
	int atom = -1;
	const char* key = lua_tostringatom(L, 2, &atom);
	int tag = lua_userdatatag(L, 1);
	if (atom >= 0)
	{
		if (pushField(L, tag, lua_touserdata(L, 1), atom))
			return 1;
		if (lua_CFunction method = gMethods[tag][atom])
		{
			lua_pushcfunction(L, method, key);
			return 1;
		}
	}
	luaL_errorL(L, "%s is not a valid member of %s", key ? key : luaL_tolstring(L, 2, nullptr), kTypeNames[tag]);
}

int valueNewIndex(lua_State* L)
{
	int tag = lua_userdatatag(L, 1);
	const char* key = luaL_tolstring(L, 2, nullptr);
	luaL_errorL(L, "%s.%s is read only and cannot be assigned to", kTypeNames[tag], key);
}

int valueNamecall(lua_State* L)
{
	int atom = -1;
	const char* name = lua_namecallatom(L, &atom);
	int tag = lua_isvector(L, 1) ? int(TagVector3) : lua_userdatatag(L, 1);
	if (atom >= 0)
		if (lua_CFunction method = gMethods[tag][atom])
			return method(L);
	luaL_errorL(L, "%s is not a valid member of %s", name, kTypeNames[tag]);
}

int vector3Index(lua_State* L)
{
	int atom = -1;
	const char* key = lua_tostringatom(L, 2, &atom);
	const float* v = lua_tovector(L, 1);
	switch (atom)
	{
	case Atom_X:
	case Atom_x: lua_pushnumber(L, v[0]); return 1;
	case Atom_Y:
	case Atom_y: lua_pushnumber(L, v[1]); return 1;
	case Atom_Z:
	case Atom_z: lua_pushnumber(L, v[2]); return 1;
	case Atom_Magnitude:
	case Atom_magnitude: lua_pushnumber(L, std::sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2])); return 1;
	case Atom_Unit:
	case Atom_unit: pushVec3(L, unit({v[0], v[1], v[2]})); return 1;
	}
	if (atom >= 0 && gMethods[TagVector3][atom])
	{
		lua_pushcfunction(L, gMethods[TagVector3][atom], key);
		return 1;
	}
	luaL_errorL(L, "%s is not a valid member of Vector3", key ? key : luaL_tolstring(L, 2, nullptr));
}

// ---------------------------------------------------------------- text

void appendNumber(std::string& out, double value, bool isFloat = true)
{
	if (!out.empty())
		out += ", ";
	char buffer[40];
	if (isFloat)
	{
		for (int digits = 6; digits <= 9; ++digits)
		{
			snprintf(buffer, sizeof buffer, "%.*g", digits, value);
			if (float(strtod(buffer, nullptr)) == float(value))
				break;
		}
	}
	else
		snprintf(buffer, sizeof buffer, "%.14g", value);
	out += buffer;
}

int valueToString(lua_State* L)
{
	const void* data = lua_touserdata(L, 1);
	std::string out;
	switch (lua_userdatatag(L, 1))
	{
	case TagVector2:
	{
		const Vec2& v = *static_cast<const Vec2*>(data);
		appendNumber(out, v.x);
		appendNumber(out, v.y);
		break;
	}
	case TagCFrame:
	{
		const Frame& f = *static_cast<const Frame*>(data);
		for (float p : f.p)
			appendNumber(out, p);
		for (auto& row : f.r)
			for (float r : row)
				appendNumber(out, r);
		break;
	}
	case TagColor3:
	{
		const Color& c = *static_cast<const Color*>(data);
		appendNumber(out, c.r);
		appendNumber(out, c.g);
		appendNumber(out, c.b);
		break;
	}
	case TagUDim:
	{
		const Dim& d = *static_cast<const Dim*>(data);
		appendNumber(out, d.scale);
		appendNumber(out, d.offset, false);
		break;
	}
	case TagUDim2:
	{
		const Dim2& d = *static_cast<const Dim2*>(data);
		std::string x, y;
		appendNumber(x, d.x.scale);
		appendNumber(x, d.x.offset, false);
		appendNumber(y, d.y.scale);
		appendNumber(y, d.y.offset, false);
		out = "{" + x + "}, {" + y + "}";
		break;
	}
	case TagRect:
	{
		const Box& b = *static_cast<const Box*>(data);
		appendNumber(out, b.min.x);
		appendNumber(out, b.min.y);
		appendNumber(out, b.max.x);
		appendNumber(out, b.max.y);
		break;
	}
	case TagRay:
	{
		const RayData& r = *static_cast<const RayData*>(data);
		std::string o, d;
		appendNumber(o, r.origin.x);
		appendNumber(o, r.origin.y);
		appendNumber(o, r.origin.z);
		appendNumber(d, r.direction.x);
		appendNumber(d, r.direction.y);
		appendNumber(d, r.direction.z);
		out = "{" + o + "}, {" + d + "}";
		break;
	}
	default: out = "Random";
	}
	lua_pushlstring(L, out.data(), out.size());
	return 1;
}

int vector3ToString(lua_State* L)
{
	const float* v = luaL_checkvector(L, 1);
	std::string out;
	for (int i = 0; i < 3; ++i)
		appendNumber(out, v[i]);
	lua_pushlstring(L, out.data(), out.size());
	return 1;
}

// ---------------------------------------------------------------- Vector3

int vector3New(lua_State* L)
{
	lua_pushvector(L, optFloat(L, 1, 0), optFloat(L, 2, 0), optFloat(L, 3, 0));
	return 1;
}

int vector3FromNormalId(lua_State* L)
{
	const char* name = enumName(L, 1);
	static const struct
	{
		const char* name;
		Vec3 axis;
	} kAxes[] = {{"Right", {1, 0, 0}}, {"Top", {0, 1, 0}}, {"Back", {0, 0, 1}}, {"Left", {-1, 0, 0}}, {"Bottom", {0, -1, 0}},
		{"Front", {0, 0, -1}}, {"X", {1, 0, 0}}, {"Y", {0, 1, 0}}, {"Z", {0, 0, 1}}};
	for (auto& axis : kAxes)
		if (name && !std::strcmp(name, axis.name))
			return pushVec3(L, axis.axis), 1;
	luaL_typeerrorL(L, 1, "NormalId");
}

template<typename Op>
int vector3Each(lua_State* L, Op op)
{
	Vec3 v = checkVec3(L, 1);
	lua_pushvector(L, op(v.x), op(v.y), op(v.z));
	return 1;
}

int vector3Abs(lua_State* L)
{
	return vector3Each(L, [](float a) { return std::fabs(a); });
}
int vector3Ceil(lua_State* L)
{
	return vector3Each(L, [](float a) { return std::ceil(a); });
}
int vector3Floor(lua_State* L)
{
	return vector3Each(L, [](float a) { return std::floor(a); });
}
int vector3Sign(lua_State* L)
{
	return vector3Each(L, [](float a) { return a > 0 ? 1.0f : a < 0 ? -1.0f : 0.0f; });
}
int vector3Dot(lua_State* L)
{
	lua_pushnumber(L, dot(checkVec3(L, 1), checkVec3(L, 2)));
	return 1;
}
int vector3Cross(lua_State* L)
{
	pushVec3(L, cross(checkVec3(L, 1), checkVec3(L, 2)));
	return 1;
}
int vector3Angle(lua_State* L)
{
	Vec3 a = checkVec3(L, 1), b = checkVec3(L, 2);
	Vec3 c = cross(a, b);
	double angle = std::atan2(double(length(c)), double(dot(a, b)));
	if (!lua_isnoneornil(L, 3) && dot(c, checkVec3(L, 3)) < 0)
		angle = -angle;
	lua_pushnumber(L, angle);
	return 1;
}
int vector3FuzzyEq(lua_State* L)
{
	Vec3 a = checkVec3(L, 1), b = checkVec3(L, 2);
	double epsilon = luaL_optnumber(L, 3, 1e-5);
	Vec3 d = sub(a, b);
	lua_pushboolean(L, dot(d, d) <= epsilon * epsilon * (dot(a, a) + 1));
	return 1;
}
int vector3Lerp(lua_State* L)
{
	Vec3 a = checkVec3(L, 1), b = checkVec3(L, 2);
	pushVec3(L, add(a, scale(sub(b, a), float(luaL_checknumber(L, 3)))));
	return 1;
}
int vector3Max(lua_State* L)
{
	Vec3 a = checkVec3(L, 1);
	for (int i = 2; i <= lua_gettop(L); ++i)
	{
		Vec3 b = checkVec3(L, i);
		a = {std::max(a.x, b.x), std::max(a.y, b.y), std::max(a.z, b.z)};
	}
	pushVec3(L, a);
	return 1;
}
int vector3Min(lua_State* L)
{
	Vec3 a = checkVec3(L, 1);
	for (int i = 2; i <= lua_gettop(L); ++i)
	{
		Vec3 b = checkVec3(L, i);
		a = {std::min(a.x, b.x), std::min(a.y, b.y), std::min(a.z, b.z)};
	}
	pushVec3(L, a);
	return 1;
}

// ---------------------------------------------------------------- Vector2

int vector2New(lua_State* L)
{
	float x = optFloat(L, 1, 0), y = optFloat(L, 2, 0);
	pushVec2(L, x, y);
	return 1;
}

template<typename Op>
int vector2Each(lua_State* L, Op op)
{
	Vec2 v = *check<Vec2>(L, 1, TagVector2);
	pushVec2(L, op(v.x), op(v.y));
	return 1;
}

int vector2Abs(lua_State* L)
{
	return vector2Each(L, [](float a) { return std::fabs(a); });
}
int vector2Ceil(lua_State* L)
{
	return vector2Each(L, [](float a) { return std::ceil(a); });
}
int vector2Floor(lua_State* L)
{
	return vector2Each(L, [](float a) { return std::floor(a); });
}
int vector2Sign(lua_State* L)
{
	return vector2Each(L, [](float a) { return a > 0 ? 1.0f : a < 0 ? -1.0f : 0.0f; });
}
int vector2Dot(lua_State* L)
{
	Vec2 a = *check<Vec2>(L, 1, TagVector2), b = *check<Vec2>(L, 2, TagVector2);
	lua_pushnumber(L, a.x * b.x + a.y * b.y);
	return 1;
}
int vector2Cross(lua_State* L)
{
	Vec2 a = *check<Vec2>(L, 1, TagVector2), b = *check<Vec2>(L, 2, TagVector2);
	lua_pushnumber(L, a.x * b.y - a.y * b.x);
	return 1;
}
int vector2Angle(lua_State* L)
{
	Vec2 a = *check<Vec2>(L, 1, TagVector2), b = *check<Vec2>(L, 2, TagVector2);
	double angle = std::atan2(double(a.x * b.y - a.y * b.x), double(a.x * b.x + a.y * b.y));
	lua_pushnumber(L, luaL_optboolean(L, 3, 0) ? angle : std::fabs(angle));
	return 1;
}
int vector2FuzzyEq(lua_State* L)
{
	Vec2 a = *check<Vec2>(L, 1, TagVector2), b = *check<Vec2>(L, 2, TagVector2);
	double epsilon = luaL_optnumber(L, 3, 1e-5);
	double dx = a.x - b.x, dy = a.y - b.y;
	lua_pushboolean(L, dx * dx + dy * dy <= epsilon * epsilon * (a.x * a.x + a.y * a.y + 1));
	return 1;
}
int vector2Lerp(lua_State* L)
{
	Vec2 a = *check<Vec2>(L, 1, TagVector2), b = *check<Vec2>(L, 2, TagVector2);
	float t = float(luaL_checknumber(L, 3));
	pushVec2(L, a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t);
	return 1;
}
int vector2Max(lua_State* L)
{
	Vec2 a = *check<Vec2>(L, 1, TagVector2);
	for (int i = 2; i <= lua_gettop(L); ++i)
	{
		Vec2 b = *check<Vec2>(L, i, TagVector2);
		a = {std::max(a.x, b.x), std::max(a.y, b.y)};
	}
	pushVec2(L, a.x, a.y);
	return 1;
}
int vector2Min(lua_State* L)
{
	Vec2 a = *check<Vec2>(L, 1, TagVector2);
	for (int i = 2; i <= lua_gettop(L); ++i)
	{
		Vec2 b = *check<Vec2>(L, i, TagVector2);
		a = {std::min(a.x, b.x), std::min(a.y, b.y)};
	}
	pushVec2(L, a.x, a.y);
	return 1;
}

// Vector2 (op) Vector2, Vector2 (op) number, number (op) Vector2.
template<typename Op>
int vector2Arithmetic(lua_State* L, bool scalars, Op op)
{
	Vec2 a, b;
	if (scalars && lua_type(L, 1) == LUA_TNUMBER)
		a.x = a.y = float(lua_tonumber(L, 1));
	else
		a = *check<Vec2>(L, 1, TagVector2);
	if (scalars && lua_type(L, 2) == LUA_TNUMBER)
		b.x = b.y = float(lua_tonumber(L, 2));
	else
		b = *check<Vec2>(L, 2, TagVector2);
	pushVec2(L, op(a.x, b.x), op(a.y, b.y));
	return 1;
}

int vector2Add(lua_State* L)
{
	return vector2Arithmetic(L, false, [](float a, float b) { return a + b; });
}
int vector2Sub(lua_State* L)
{
	return vector2Arithmetic(L, false, [](float a, float b) { return a - b; });
}
int vector2Mul(lua_State* L)
{
	return vector2Arithmetic(L, true, [](float a, float b) { return a * b; });
}
int vector2Div(lua_State* L)
{
	return vector2Arithmetic(L, true, [](float a, float b) { return a / b; });
}
int vector2IDiv(lua_State* L)
{
	return vector2Arithmetic(L, true, [](float a, float b) { return std::floor(a / b); });
}
int vector2Unm(lua_State* L)
{
	return vector2Each(L, [](float a) { return -a; });
}
int vector2Eq(lua_State* L)
{
	Vec2 a = *check<Vec2>(L, 1, TagVector2), b = *check<Vec2>(L, 2, TagVector2);
	lua_pushboolean(L, a.x == b.x && a.y == b.y);
	return 1;
}

// ---------------------------------------------------------------- CFrame

int pushFrame(lua_State* L, const Frame& f)
{
	*push<Frame>(L, TagCFrame) = f;
	return 1;
}

Frame& checkFrame(lua_State* L, int index)
{
	return *check<Frame>(L, index, TagCFrame);
}

Vec3 optUp(lua_State* L, int index)
{
	return lua_isnoneornil(L, index) ? Vec3{0, 1, 0} : checkVec3(L, index);
}

int cframeNew(lua_State* L)
{
	int count = lua_gettop(L);
	if (count == 0)
		return pushFrame(L, identityFrame());
	if (lua_isvector(L, 1))
	{
		if (count >= 2 && !lua_isnil(L, 2))
			return pushFrame(L, lookAlong(checkVec3(L, 1), sub(checkVec3(L, 2), checkVec3(L, 1)), {0, 1, 0}));
		Frame f = identityFrame();
		setPosition(f, checkVec3(L, 1));
		return pushFrame(L, f);
	}
	if (count != 3 && count != 7 && count != 12)
		luaL_errorL(L, "Invalid number of arguments: %d", count);
	double n[12];
	for (int i = 0; i < count; ++i)
		n[i] = luaL_checknumber(L, i + 1);
	Frame f = identityFrame();
	if (count == 7)
		f = fromQuaternion({n[3], n[4], n[5], n[6]});
	else if (count == 12)
		for (int i = 0; i < 9; ++i)
			f.r[i / 3][i % 3] = float(n[i + 3]);
	setPosition(f, {float(n[0]), float(n[1]), float(n[2])});
	return pushFrame(L, f);
}

int cframeLookAt(lua_State* L)
{
	Vec3 at = checkVec3(L, 1);
	return pushFrame(L, lookAlong(at, sub(checkVec3(L, 2), at), optUp(L, 3)));
}

int cframeLookAlong(lua_State* L)
{
	return pushFrame(L, lookAlong(checkVec3(L, 1), checkVec3(L, 2), optUp(L, 3)));
}

int cframeBetween(lua_State* L)
{
	Vec3 a = unit(checkVec3(L, 1)), b = unit(checkVec3(L, 2));
	Vec3 axis = cross(a, b);
	double size = length(axis), cosine = dot(a, b);
	if (size < 1e-7)
	{
		if (cosine > 0)
			return pushFrame(L, identityFrame());
		axis = std::fabs(a.x) < 0.9f ? cross(a, {1, 0, 0}) : cross(a, {0, 1, 0});
	}
	return pushFrame(L, fromAxisAngle(axis, std::atan2(size, cosine)));
}

int eulerNew(lua_State* L, const char* orderName)
{
	double angles[3];
	for (int i = 0; i < 3; ++i)
		angles[i] = luaL_checknumber(L, i + 1);
	int order[3];
	if (!parseOrder(orderName, order))
		luaL_errorL(L, "invalid RotationOrder");
	return pushFrame(L, fromEuler(angles, order));
}

int cframeFromEuler(lua_State* L)
{
	return eulerNew(L, enumName(L, 4));
}
int cframeFromXYZ(lua_State* L)
{
	return eulerNew(L, "XYZ");
}
int cframeFromYXZ(lua_State* L)
{
	return eulerNew(L, "YXZ");
}

int cframeFromAxisAngle(lua_State* L)
{
	return pushFrame(L, fromAxisAngle(checkVec3(L, 1), luaL_checknumber(L, 2)));
}

int cframeFromMatrix(lua_State* L)
{
	Vec3 p = checkVec3(L, 1), x = checkVec3(L, 2), y = checkVec3(L, 3);
	Vec3 z = lua_isnoneornil(L, 4) ? unit(cross(x, y)) : checkVec3(L, 4);
	return pushFrame(L, fromColumns(p, x, y, z));
}

int cframeInverse(lua_State* L)
{
	return pushFrame(L, inverse(checkFrame(L, 1)));
}

int cframeLerp(lua_State* L)
{
	Frame a = checkFrame(L, 1), b = checkFrame(L, 2);
	double t = luaL_checknumber(L, 3);
	Quaternion p = toQuaternion(a), q = toQuaternion(b);
	double cosine = p.x * q.x + p.y * q.y + p.z * q.z + p.w * q.w;
	if (cosine < 0)
	{
		q = {-q.x, -q.y, -q.z, -q.w};
		cosine = -cosine;
	}
	double u = 1 - t, v = t;
	if (cosine < 0.99999)
	{
		double angle = std::acos(cosine), s = std::sin(angle);
		u = std::sin(u * angle) / s;
		v = std::sin(v * angle) / s;
	}
	Frame out = t == 0 ? a : t == 1 ? b : fromQuaternion({p.x * u + q.x * v, p.y * u + q.y * v, p.z * u + q.z * v, p.w * u + q.w * v});
	setPosition(out, add(position(a), scale(sub(position(b), position(a)), float(t))));
	return pushFrame(L, out);
}

int cframeOrthonormalize(lua_State* L)
{
	Frame f = checkFrame(L, 1);
	Vec3 x = unit(column(f, 0));
	Vec3 y = column(f, 1);
	y = unit(sub(y, scale(x, dot(x, y))));
	return pushFrame(L, fromColumns(position(f), x, y, cross(x, y)));
}

int cframeToWorldSpace(lua_State* L)
{
	Frame self = checkFrame(L, 1);
	int count = lua_gettop(L);
	luaL_checkstack(L, count, "ToWorldSpace");
	for (int i = 2; i <= count; ++i)
		pushFrame(L, multiply(self, checkFrame(L, i)));
	return count - 1;
}

int cframeToObjectSpace(lua_State* L)
{
	Frame self = inverse(checkFrame(L, 1));
	int count = lua_gettop(L);
	luaL_checkstack(L, count, "ToObjectSpace");
	for (int i = 2; i <= count; ++i)
		pushFrame(L, multiply(self, checkFrame(L, i)));
	return count - 1;
}

template<typename Op>
int cframeEachVector(lua_State* L, Op op)
{
	Frame self = checkFrame(L, 1);
	int count = lua_gettop(L);
	luaL_checkstack(L, count, "vectors");
	for (int i = 2; i <= count; ++i)
		pushVec3(L, op(self, checkVec3(L, i)));
	return count - 1;
}

int cframePointToWorld(lua_State* L)
{
	return cframeEachVector(L, [](const Frame& f, const Vec3& v) { return add(rotate(f, v), position(f)); });
}
int cframePointToObject(lua_State* L)
{
	return cframeEachVector(L, [](const Frame& f, const Vec3& v) { return unrotate(f, sub(v, position(f))); });
}
int cframeVectorToWorld(lua_State* L)
{
	return cframeEachVector(L, [](const Frame& f, const Vec3& v) { return rotate(f, v); });
}
int cframeVectorToObject(lua_State* L)
{
	return cframeEachVector(L, [](const Frame& f, const Vec3& v) { return unrotate(f, v); });
}

int cframeComponents(lua_State* L)
{
	Frame f = checkFrame(L, 1);
	luaL_checkstack(L, 12, "GetComponents");
	for (float p : f.p)
		lua_pushnumber(L, p);
	for (auto& row : f.r)
		for (float r : row)
			lua_pushnumber(L, r);
	return 12;
}

int eulerGet(lua_State* L, const char* orderName)
{
	Frame f = checkFrame(L, 1);
	int order[3];
	if (!parseOrder(orderName, order))
		luaL_errorL(L, "invalid RotationOrder");
	double angles[3];
	toEuler(f, order, angles);
	for (double angle : angles)
		lua_pushnumber(L, angle);
	return 3;
}

int cframeToEuler(lua_State* L)
{
	return eulerGet(L, enumName(L, 2));
}
int cframeToXYZ(lua_State* L)
{
	return eulerGet(L, "XYZ");
}
int cframeToYXZ(lua_State* L)
{
	return eulerGet(L, "YXZ");
}

int cframeToAxisAngle(lua_State* L)
{
	Quaternion q = toQuaternion(checkFrame(L, 1));
	if (q.w < 0)
		q = {-q.x, -q.y, -q.z, -q.w};
	double s = std::sqrt(q.x * q.x + q.y * q.y + q.z * q.z);
	if (s < 1e-9)
	{
		lua_pushvector(L, 1, 0, 0);
		lua_pushnumber(L, 0);
		return 2;
	}
	lua_pushvector(L, float(q.x / s), float(q.y / s), float(q.z / s));
	lua_pushnumber(L, 2 * std::atan2(s, q.w));
	return 2;
}

int cframeFuzzyEq(lua_State* L)
{
	Frame a = checkFrame(L, 1), b = checkFrame(L, 2);
	double epsilon = luaL_optnumber(L, 3, 1e-5);
	bool close = true;
	for (int i = 0; i < 3; ++i)
	{
		close = close && std::fabs(double(a.p[i]) - b.p[i]) <= epsilon * std::max(1.0, std::fabs(double(a.p[i])));
		for (int j = 0; j < 3; ++j)
			close = close && std::fabs(double(a.r[i][j]) - b.r[i][j]) <= epsilon;
	}
	lua_pushboolean(L, close);
	return 1;
}

int cframeAngleBetween(lua_State* L)
{
	lua_pushnumber(L, angleBetween(checkFrame(L, 1), checkFrame(L, 2)));
	return 1;
}

int cframeMul(lua_State* L)
{
	const Frame& a = checkFrame(L, 1);
	if (const float* v = lua_tovector(L, 2))
	{
		pushVec3(L, add(rotate(a, {v[0], v[1], v[2]}), position(a)));
		return 1;
	}
	return pushFrame(L, multiply(a, checkFrame(L, 2)));
}
int cframeAdd(lua_State* L)
{
	Frame f = checkFrame(L, 1);
	setPosition(f, add(position(f), checkVec3(L, 2)));
	return pushFrame(L, f);
}
int cframeSub(lua_State* L)
{
	Frame f = checkFrame(L, 1);
	setPosition(f, sub(position(f), checkVec3(L, 2)));
	return pushFrame(L, f);
}
int cframeEq(lua_State* L)
{
	const Frame &a = checkFrame(L, 1), &b = checkFrame(L, 2);
	bool same = true;
	for (int i = 0; i < 3; ++i)
	{
		same = same && a.p[i] == b.p[i];
		for (int j = 0; j < 3; ++j)
			same = same && a.r[i][j] == b.r[i][j];
	}
	lua_pushboolean(L, same);
	return 1;
}

// ---------------------------------------------------------------- Color3

int pushColor(lua_State* L, double r, double g, double b)
{
	*push<Color>(L, TagColor3) = {float(r), float(g), float(b)};
	return 1;
}

int colorNew(lua_State* L)
{
	double r = luaL_optnumber(L, 1, 0), g = luaL_optnumber(L, 2, 0), b = luaL_optnumber(L, 3, 0);
	return pushColor(L, r, g, b);
}

int colorFromRGB(lua_State* L)
{
	double r = luaL_optnumber(L, 1, 0), g = luaL_optnumber(L, 2, 0), b = luaL_optnumber(L, 3, 0);
	return pushColor(L, r / 255, g / 255, b / 255);
}

int colorFromHSV(lua_State* L)
{
	double h = luaL_checknumber(L, 1), s = luaL_checknumber(L, 2), v = luaL_checknumber(L, 3);
	if (s == 0)
		return pushColor(L, v, v, v);
	double sector = std::fmod(h, 1.0) * 6;
	if (sector < 0)
		sector += 6;
	int i = int(sector);
	double f = sector - i, p = v * (1 - s), q = v * (1 - s * f), t = v * (1 - s * (1 - f));
	switch (i)
	{
	case 0: return pushColor(L, v, t, p);
	case 1: return pushColor(L, q, v, p);
	case 2: return pushColor(L, p, v, t);
	case 3: return pushColor(L, p, q, v);
	case 4: return pushColor(L, t, p, v);
	default: return pushColor(L, v, p, q);
	}
}

int colorFromHex(lua_State* L)
{
	size_t length = 0;
	const char* text = luaL_checklstring(L, 1, &length);
	if (length > 0 && text[0] == '#')
	{
		++text;
		--length;
	}
	int digits[6];
	bool valid = length == 3 || length == 6;
	for (size_t i = 0; valid && i < length; ++i)
	{
		char c = char(text[i] | ' ');
		digits[i] = c >= '0' && c <= '9' ? c - '0' : c >= 'a' && c <= 'f' ? c - 'a' + 10 : -1;
		valid = digits[i] >= 0;
	}
	if (!valid)
		luaL_errorL(L, "Unable to convert characters to hex value");
	double c[3];
	for (int i = 0; i < 3; ++i)
		c[i] = length == 3 ? digits[i] * 17 : digits[i * 2] * 16 + digits[i * 2 + 1];
	return pushColor(L, c[0] / 255, c[1] / 255, c[2] / 255);
}

int colorLerp(lua_State* L)
{
	Color a = *check<Color>(L, 1, TagColor3), b = *check<Color>(L, 2, TagColor3);
	double t = luaL_checknumber(L, 3);
	return pushColor(L, a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t);
}

int colorToHSV(lua_State* L)
{
	Color c = *check<Color>(L, 1, TagColor3);
	double high = std::max({c.r, c.g, c.b}), low = std::min({c.r, c.g, c.b}), range = high - low;
	double h = 0;
	if (range > 0)
	{
		if (high == c.r)
			h = (c.g - c.b) / range + (c.g < c.b ? 6 : 0);
		else if (high == c.g)
			h = (c.b - c.r) / range + 2;
		else
			h = (c.r - c.g) / range + 4;
		h /= 6;
	}
	lua_pushnumber(L, h);
	lua_pushnumber(L, high > 0 ? range / high : 0);
	lua_pushnumber(L, high);
	return 3;
}

int colorToHex(lua_State* L)
{
	Color c = *check<Color>(L, 1, TagColor3);
	auto channel = [](float v) { return int(std::lround(std::clamp(v, 0.0f, 1.0f) * 255)); };
	char text[8];
	snprintf(text, sizeof text, "%02x%02x%02x", channel(c.r), channel(c.g), channel(c.b));
	lua_pushstring(L, text);
	return 1;
}

double luminance(const Color& c)
{
	auto linear = [](double v)
	{
		v = std::clamp(v, 0.0, 1.0);
		return v <= 0.04045 ? v / 12.92 : std::pow((v + 0.055) / 1.055, 2.4);
	};
	return 0.2126 * linear(c.r) + 0.7152 * linear(c.g) + 0.0722 * linear(c.b);
}

double contrast(const Color& a, const Color& b)
{
	double high = luminance(a), low = luminance(b);
	if (high < low)
		std::swap(high, low);
	return (high + 0.05) / (low + 0.05);
}

int colorLuminance(lua_State* L)
{
	lua_pushnumber(L, luminance(*check<Color>(L, 1, TagColor3)));
	return 1;
}

int colorContrastRatio(lua_State* L)
{
	lua_pushnumber(L, contrast(*check<Color>(L, 1, TagColor3), *check<Color>(L, 2, TagColor3)));
	return 1;
}

int colorContrasting(lua_State* L)
{
	Color self = *check<Color>(L, 1, TagColor3);
	if (lua_gettop(L) == 1)
	{
		pushColor(L, 0, 0, 0);
		pushColor(L, 1, 1, 1);
	}
	int best = 2;
	for (int i = 3; i <= lua_gettop(L); ++i)
		if (contrast(self, *check<Color>(L, i, TagColor3)) > contrast(self, *check<Color>(L, best, TagColor3)))
			best = i;
	lua_pushvalue(L, best);
	return 1;
}

int colorEq(lua_State* L)
{
	Color a = *check<Color>(L, 1, TagColor3), b = *check<Color>(L, 2, TagColor3);
	lua_pushboolean(L, a.r == b.r && a.g == b.g && a.b == b.b);
	return 1;
}

// ---------------------------------------------------------------- UDim, UDim2

int udimNew(lua_State* L)
{
	Dim d = {optFloat(L, 1, 0), toOffset(luaL_optnumber(L, 2, 0))};
	pushDim(L, d);
	return 1;
}
int udimAdd(lua_State* L)
{
	Dim a = *check<Dim>(L, 1, TagUDim), b = *check<Dim>(L, 2, TagUDim);
	pushDim(L, {a.scale + b.scale, a.offset + b.offset});
	return 1;
}
int udimSub(lua_State* L)
{
	Dim a = *check<Dim>(L, 1, TagUDim), b = *check<Dim>(L, 2, TagUDim);
	pushDim(L, {a.scale - b.scale, a.offset - b.offset});
	return 1;
}
int udimUnm(lua_State* L)
{
	Dim a = *check<Dim>(L, 1, TagUDim);
	pushDim(L, {-a.scale, -a.offset});
	return 1;
}
int udimEq(lua_State* L)
{
	Dim a = *check<Dim>(L, 1, TagUDim), b = *check<Dim>(L, 2, TagUDim);
	lua_pushboolean(L, a.scale == b.scale && a.offset == b.offset);
	return 1;
}

int pushDim2(lua_State* L, const Dim2& d)
{
	*push<Dim2>(L, TagUDim2) = d;
	return 1;
}

int udim2New(lua_State* L)
{
	if (lua_touserdatatagged(L, 1, TagUDim))
	{
		Dim x = *check<Dim>(L, 1, TagUDim), y = *check<Dim>(L, 2, TagUDim);
		return pushDim2(L, {x, y});
	}
	Dim2 d = {{optFloat(L, 1, 0), toOffset(luaL_optnumber(L, 2, 0))}, {optFloat(L, 3, 0), toOffset(luaL_optnumber(L, 4, 0))}};
	return pushDim2(L, d);
}
int udim2FromScale(lua_State* L)
{
	Dim2 d = {{optFloat(L, 1, 0), 0}, {optFloat(L, 2, 0), 0}};
	return pushDim2(L, d);
}
int udim2FromOffset(lua_State* L)
{
	Dim2 d = {{0, toOffset(luaL_optnumber(L, 1, 0))}, {0, toOffset(luaL_optnumber(L, 2, 0))}};
	return pushDim2(L, d);
}
int udim2Lerp(lua_State* L)
{
	Dim2 a = *check<Dim2>(L, 1, TagUDim2), b = *check<Dim2>(L, 2, TagUDim2);
	double t = luaL_checknumber(L, 3);
	auto mix = [t](const Dim& p, const Dim& q) { return Dim{float(p.scale + (q.scale - p.scale) * t), toOffset(p.offset + (q.offset - p.offset) * t)}; };
	return pushDim2(L, {mix(a.x, b.x), mix(a.y, b.y)});
}
int udim2Add(lua_State* L)
{
	Dim2 a = *check<Dim2>(L, 1, TagUDim2), b = *check<Dim2>(L, 2, TagUDim2);
	return pushDim2(L, {{a.x.scale + b.x.scale, a.x.offset + b.x.offset}, {a.y.scale + b.y.scale, a.y.offset + b.y.offset}});
}
int udim2Sub(lua_State* L)
{
	Dim2 a = *check<Dim2>(L, 1, TagUDim2), b = *check<Dim2>(L, 2, TagUDim2);
	return pushDim2(L, {{a.x.scale - b.x.scale, a.x.offset - b.x.offset}, {a.y.scale - b.y.scale, a.y.offset - b.y.offset}});
}
int udim2Unm(lua_State* L)
{
	Dim2 a = *check<Dim2>(L, 1, TagUDim2);
	return pushDim2(L, {{-a.x.scale, -a.x.offset}, {-a.y.scale, -a.y.offset}});
}
int udim2Eq(lua_State* L)
{
	Dim2 a = *check<Dim2>(L, 1, TagUDim2), b = *check<Dim2>(L, 2, TagUDim2);
	lua_pushboolean(L, a.x.scale == b.x.scale && a.x.offset == b.x.offset && a.y.scale == b.y.scale && a.y.offset == b.y.offset);
	return 1;
}

// ---------------------------------------------------------------- Rect, Ray

int rectNew(lua_State* L)
{
	Box box = {{0, 0}, {0, 0}};
	if (lua_touserdatatagged(L, 1, TagVector2))
		box = {*check<Vec2>(L, 1, TagVector2), *check<Vec2>(L, 2, TagVector2)};
	else if (lua_gettop(L) > 0)
		box = {{float(luaL_checknumber(L, 1)), float(luaL_checknumber(L, 2))}, {float(luaL_checknumber(L, 3)), float(luaL_checknumber(L, 4))}};
	*push<Box>(L, TagRect) = {{std::min(box.min.x, box.max.x), std::min(box.min.y, box.max.y)},
		{std::max(box.min.x, box.max.x), std::max(box.min.y, box.max.y)}};
	return 1;
}
int rectEq(lua_State* L)
{
	lua_pushboolean(L, !std::memcmp(check<Box>(L, 1, TagRect), check<Box>(L, 2, TagRect), sizeof(Box)));
	return 1;
}

int rayNew(lua_State* L)
{
	Vec3 origin = lua_isnoneornil(L, 1) ? Vec3{0, 0, 0} : checkVec3(L, 1);
	Vec3 direction = lua_isnoneornil(L, 2) ? Vec3{0, 0, 0} : checkVec3(L, 2);
	*push<RayData>(L, TagRay) = {origin, direction};
	return 1;
}
Vec3 closestOnRay(const RayData& r, const Vec3& point)
{
	float t = dot(sub(point, r.origin), r.direction) / dot(r.direction, r.direction);
	return t > 0 ? add(r.origin, scale(r.direction, t)) : r.origin;
}
int rayClosestPoint(lua_State* L)
{
	pushVec3(L, closestOnRay(*check<RayData>(L, 1, TagRay), checkVec3(L, 2)));
	return 1;
}
int rayDistance(lua_State* L)
{
	Vec3 point = checkVec3(L, 2);
	lua_pushnumber(L, length(sub(point, closestOnRay(*check<RayData>(L, 1, TagRay), point))));
	return 1;
}
int rayEq(lua_State* L)
{
	lua_pushboolean(L, !std::memcmp(check<RayData>(L, 1, TagRay), check<RayData>(L, 2, TagRay), sizeof(RayData)));
	return 1;
}

// ---------------------------------------------------------------- Random (PCG32, the generator behind Luau's math.random)

uint32_t nextBits(uint64_t& state)
{
	uint64_t old = state;
	state = old * 6364136223846793005ULL + (105 | 1);
	uint32_t shifted = uint32_t(((old >> 18u) ^ old) >> 27u);
	uint32_t rotation = uint32_t(old >> 59u);
	return (shifted >> rotation) | (shifted << ((0u - rotation) & 31));
}

void seedBits(uint64_t& state, uint64_t seed)
{
	state = 0;
	nextBits(state);
	state += seed;
	nextBits(state);
}

double nextUnit(uint64_t& state)
{
	uint32_t low = nextBits(state);
	uint32_t high = nextBits(state);
	return std::ldexp(double(low | (uint64_t(high) << 32)), -64);
}

double nextBetween(lua_State* L, uint64_t& state, double low, double high)
{
	if (low > high)
		luaL_errorL(L, "invalid argument #2 to 'NextInteger' (interval is empty)");
	uint64_t range = uint64_t(int64_t(high) - int64_t(low));
	if (range >= UINT32_MAX)
		return low + std::floor(nextUnit(state) * (double(range) + 1));
	return low + double(((range + 1) * nextBits(state)) >> 32);
}

int randomNew(lua_State* L)
{
	double seed = luaL_checknumber(L, 1);
	seedBits(push<RandomState>(L, TagRandom)->state, uint64_t(int64_t(seed)));
	return 1;
}
int randomNextNumber(lua_State* L)
{
	uint64_t& state = check<RandomState>(L, 1, TagRandom)->state;
	double low = 0, high = 1;
	if (lua_gettop(L) > 1)
	{
		low = luaL_checknumber(L, 2);
		high = luaL_checknumber(L, 3);
	}
	lua_pushnumber(L, low + (high - low) * nextUnit(state));
	return 1;
}
int randomNextInteger(lua_State* L)
{
	uint64_t& state = check<RandomState>(L, 1, TagRandom)->state;
	double low = std::floor(luaL_checknumber(L, 2)), high = std::floor(luaL_checknumber(L, 3));
	lua_pushnumber(L, nextBetween(L, state, low, high));
	return 1;
}
int randomNextUnitVector(lua_State* L)
{
	uint64_t& state = check<RandomState>(L, 1, TagRandom)->state;
	double z = 2 * nextUnit(state) - 1, angle = 2 * 3.14159265358979323846 * nextUnit(state);
	double radius = std::sqrt(std::max(0.0, 1 - z * z));
	lua_pushvector(L, float(radius * std::cos(angle)), float(radius * std::sin(angle)), float(z));
	return 1;
}
int randomShuffle(lua_State* L)
{
	uint64_t& state = check<RandomState>(L, 1, TagRandom)->state;
	luaL_checktype(L, 2, LUA_TTABLE);
	int count = lua_objlen(L, 2);
	for (int i = 1; i <= count; ++i)
	{
		lua_rawgeti(L, 2, i);
		if (lua_isnil(L, -1))
			luaL_errorL(L, "invalid argument #1 to 'Shuffle' (table contains nil values)");
		lua_pop(L, 1);
	}
	if (lua_getreadonly(L, 2))
		luaL_errorL(L, "attempt to modify a readonly table");
	for (int i = count; i > 1; --i)
	{
		int j = int(nextBetween(L, state, 1, i));
		lua_rawgeti(L, 2, i);
		lua_rawgeti(L, 2, j);
		lua_rawseti(L, 2, i);
		lua_rawseti(L, 2, j);
	}
	return 0;
}
int randomClone(lua_State* L)
{
	uint64_t state = check<RandomState>(L, 1, TagRandom)->state;
	push<RandomState>(L, TagRandom)->state = state;
	return 1;
}

// math.random and math.randomseed with their own state (upvalue 1), so that every peer has a repeatable sequence.
int mathRandom(lua_State* L)
{
	uint64_t& state = static_cast<RandomState*>(lua_touserdata(L, lua_upvalueindex(1)))->state;
	int count = lua_gettop(L);
	if (count == 0)
	{
		lua_pushnumber(L, nextUnit(state));
		return 1;
	}
	if (count > 2)
		luaL_errorL(L, "wrong number of arguments");
	int low = count == 2 ? luaL_checkinteger(L, 1) : 1;
	int high = luaL_checkinteger(L, count);
	if (low > high)
		luaL_argerrorL(L, count, "interval is empty");
	lua_pushnumber(L, nextBetween(L, state, low, high));
	return 1;
}
int mathRandomSeed(lua_State* L)
{
	seedBits(static_cast<RandomState*>(lua_touserdata(L, lua_upvalueindex(1)))->state, uint64_t(int64_t(luaL_checknumber(L, 1))));
	return 0;
}

// host.seededMath(seed) -> random, randomseed
int seededMath(lua_State* L)
{
	double seed = luaL_checknumber(L, 1);
	seedBits(push<RandomState>(L, TagRandom)->state, uint64_t(int64_t(seed)));
	lua_pushvalue(L, -1);
	lua_pushcclosure(L, mathRandom, "random", 1);
	lua_insert(L, -2);
	lua_pushcclosure(L, mathRandomSeed, "randomseed", 1);
	return 2;
}

// ---------------------------------------------------------------- registration

struct Entry
{
	Atom atom;
	lua_CFunction function;
};

void addMethods(Tag tag, std::initializer_list<Entry> entries)
{
	for (const Entry& entry : entries)
		gMethods[tag][entry.atom] = entry.function;
}

void makeMetatable(lua_State* L, Tag tag, std::initializer_list<luaL_Reg> metamethods)
{
	lua_newtable(L);
	lua_pushstring(L, kTypeNames[tag]);
	lua_setfield(L, -2, "__type");
	lua_pushstring(L, "The metatable is locked");
	lua_setfield(L, -2, "__metatable");
	const luaL_Reg common[] = {{"__index", valueIndex}, {"__newindex", valueNewIndex}, {"__namecall", valueNamecall}, {"__tostring", valueToString}};
	for (const luaL_Reg& r : common)
	{
		lua_pushcfunction(L, r.func, r.name);
		lua_setfield(L, -2, r.name);
	}
	for (const luaL_Reg& r : metamethods)
	{
		lua_pushcfunction(L, r.func, r.name);
		lua_setfield(L, -2, r.name);
	}
	lua_setreadonly(L, -1, true);
	lua_setuserdatametatable(L, tag);
}

// Pushes nothing; adds a constructor table called like the type to the table on top of the stack.
void addLibrary(lua_State* L, Tag tag, std::initializer_list<luaL_Reg> functions)
{
	lua_newtable(L);
	for (const luaL_Reg& r : functions)
	{
		lua_pushcfunction(L, r.func, r.name);
		lua_setfield(L, -2, r.name);
	}
	lua_setfield(L, -2, kTypeNames[tag]);
}

template<typename Push>
void addConstant(lua_State* L, Tag tag, const char* name, Push pushValue)
{
	lua_getfield(L, -1, kTypeNames[tag]);
	pushValue();
	lua_setfield(L, -2, name);
	lua_pop(L, 1);
}

void registerMethods()
{
	addMethods(TagVector3, {{Atom_Abs, vector3Abs}, {Atom_Ceil, vector3Ceil}, {Atom_Floor, vector3Floor}, {Atom_Sign, vector3Sign}, {Atom_Cross, vector3Cross},
							   {Atom_Angle, vector3Angle}, {Atom_Dot, vector3Dot}, {Atom_FuzzyEq, vector3FuzzyEq}, {Atom_isClose, vector3FuzzyEq}, {Atom_Lerp, vector3Lerp},
							   {Atom_lerp, vector3Lerp}, {Atom_Max, vector3Max}, {Atom_Min, vector3Min}});
	addMethods(TagVector2, {{Atom_Abs, vector2Abs}, {Atom_Ceil, vector2Ceil}, {Atom_Floor, vector2Floor}, {Atom_Sign, vector2Sign}, {Atom_Cross, vector2Cross},
							   {Atom_Angle, vector2Angle}, {Atom_Dot, vector2Dot}, {Atom_FuzzyEq, vector2FuzzyEq}, {Atom_Lerp, vector2Lerp}, {Atom_lerp, vector2Lerp},
							   {Atom_Max, vector2Max}, {Atom_Min, vector2Min}});
	addMethods(TagCFrame, {{Atom_Inverse, cframeInverse}, {Atom_inverse, cframeInverse}, {Atom_Lerp, cframeLerp}, {Atom_lerp, cframeLerp},
							  {Atom_Orthonormalize, cframeOrthonormalize}, {Atom_ToWorldSpace, cframeToWorldSpace}, {Atom_toWorldSpace, cframeToWorldSpace},
							  {Atom_ToObjectSpace, cframeToObjectSpace}, {Atom_toObjectSpace, cframeToObjectSpace}, {Atom_PointToWorldSpace, cframePointToWorld},
							  {Atom_pointToWorldSpace, cframePointToWorld}, {Atom_PointToObjectSpace, cframePointToObject}, {Atom_pointToObjectSpace, cframePointToObject},
							  {Atom_VectorToWorldSpace, cframeVectorToWorld}, {Atom_vectorToWorldSpace, cframeVectorToWorld}, {Atom_VectorToObjectSpace, cframeVectorToObject},
							  {Atom_vectorToObjectSpace, cframeVectorToObject}, {Atom_GetComponents, cframeComponents}, {Atom_components, cframeComponents},
							  {Atom_ToEulerAngles, cframeToEuler}, {Atom_toEulerAngles, cframeToEuler}, {Atom_ToEulerAnglesXYZ, cframeToXYZ}, {Atom_toEulerAnglesXYZ, cframeToXYZ},
							  {Atom_ToEulerAnglesYXZ, cframeToYXZ}, {Atom_toEulerAnglesYXZ, cframeToYXZ}, {Atom_ToOrientation, cframeToYXZ}, {Atom_toOrientation, cframeToYXZ},
							  {Atom_ToAxisAngle, cframeToAxisAngle}, {Atom_toAxisAngle, cframeToAxisAngle}, {Atom_FuzzyEq, cframeFuzzyEq}, {Atom_AngleBetween, cframeAngleBetween}});
	addMethods(TagColor3, {{Atom_Lerp, colorLerp}, {Atom_lerp, colorLerp}, {Atom_ToHSV, colorToHSV}, {Atom_ToHex, colorToHex}, {Atom_GetLuminance, colorLuminance},
							  {Atom_GetContrastRatio, colorContrastRatio}, {Atom_GetContrastingColor, colorContrasting}});
	addMethods(TagUDim2, {{Atom_Lerp, udim2Lerp}, {Atom_lerp, udim2Lerp}});
	addMethods(TagRay, {{Atom_ClosestPoint, rayClosestPoint}, {Atom_Distance, rayDistance}});
	addMethods(TagRandom, {{Atom_NextInteger, randomNextInteger}, {Atom_NextNumber, randomNextNumber}, {Atom_NextUnitVector, randomNextUnitVector},
							  {Atom_Shuffle, randomShuffle}, {Atom_Clone, randomClone}});
}

} // namespace

// Gives the `vector` type the members of Vector3. Kept apart so that small tools can install their own metatable instead.
static int installVector3(lua_State* L)
{
	lua_pushvector(L, 0, 0, 0);
	lua_newtable(L);
	lua_pushstring(L, "Vector3");
	lua_setfield(L, -2, "__type");
	lua_pushstring(L, "The metatable is locked");
	lua_setfield(L, -2, "__metatable");
	lua_pushcfunction(L, vector3Index, "__index");
	lua_setfield(L, -2, "__index");
	lua_pushcfunction(L, valueNamecall, "__namecall");
	lua_setfield(L, -2, "__namecall");
	lua_pushcfunction(L, vector3ToString, "__tostring");
	lua_setfield(L, -2, "__tostring");
	lua_setreadonly(L, -1, true);
	lua_setmetatable(L, -2);
	lua_pop(L, 1);
	return 0;
}

void registerDatatypes(lua_State* L)
{
	lua_callbacks(L)->useratom = atomOf;
	registerMethods();
	makeMetatable(L, TagVector2, {{"__add", vector2Add}, {"__sub", vector2Sub}, {"__mul", vector2Mul}, {"__div", vector2Div}, {"__idiv", vector2IDiv},
									 {"__unm", vector2Unm}, {"__eq", vector2Eq}});
	makeMetatable(L, TagCFrame, {{"__mul", cframeMul}, {"__add", cframeAdd}, {"__sub", cframeSub}, {"__eq", cframeEq}});
	makeMetatable(L, TagColor3, {{"__eq", colorEq}});
	makeMetatable(L, TagUDim, {{"__add", udimAdd}, {"__sub", udimSub}, {"__unm", udimUnm}, {"__eq", udimEq}});
	makeMetatable(L, TagUDim2, {{"__add", udim2Add}, {"__sub", udim2Sub}, {"__unm", udim2Unm}, {"__eq", udim2Eq}});
	makeMetatable(L, TagRect, {{"__eq", rectEq}});
	makeMetatable(L, TagRay, {{"__eq", rayEq}});
	makeMetatable(L, TagRandom, {});

	// The `host` table is on top of the stack.
	lua_newtable(L);
	addLibrary(L, TagVector3, {{"new", vector3New}, {"FromNormalId", vector3FromNormalId}, {"fromNormalId", vector3FromNormalId}, {"FromAxis", vector3FromNormalId},
								  {"fromAxis", vector3FromNormalId}, {"max", vector3Max}, {"min", vector3Min}});
	addLibrary(L, TagVector2, {{"new", vector2New}, {"max", vector2Max}, {"min", vector2Min}});
	addLibrary(L, TagCFrame, {{"new", cframeNew}, {"lookAt", cframeLookAt}, {"lookAlong", cframeLookAlong}, {"fromRotationBetweenVectors", cframeBetween},
								 {"fromEulerAngles", cframeFromEuler}, {"fromEulerAnglesXYZ", cframeFromXYZ}, {"fromEulerAnglesYXZ", cframeFromYXZ}, {"Angles", cframeFromXYZ},
								 {"fromOrientation", cframeFromYXZ}, {"fromAxisAngle", cframeFromAxisAngle}, {"fromMatrix", cframeFromMatrix}});
	addLibrary(L, TagColor3, {{"new", colorNew}, {"fromRGB", colorFromRGB}, {"fromHSV", colorFromHSV}, {"fromHex", colorFromHex}, {"toHSV", colorToHSV}});
	addLibrary(L, TagUDim, {{"new", udimNew}});
	addLibrary(L, TagUDim2, {{"new", udim2New}, {"fromScale", udim2FromScale}, {"fromOffset", udim2FromOffset}});
	addLibrary(L, TagRect, {{"new", rectNew}});
	addLibrary(L, TagRay, {{"new", rayNew}});
	addLibrary(L, TagRandom, {{"new", randomNew}});

	const struct
	{
		const char* name;
		Vec3 value;
	} kVectors[] = {{"zero", {0, 0, 0}}, {"one", {1, 1, 1}}, {"xAxis", {1, 0, 0}}, {"yAxis", {0, 1, 0}}, {"zAxis", {0, 0, 1}}};
	for (auto& constant : kVectors)
	{
		addConstant(L, TagVector3, constant.name, [&] { pushVec3(L, constant.value); });
		if (constant.name[0] != 'z' || constant.name[1] == 'e')
			addConstant(L, TagVector2, constant.name, [&] { pushVec2(L, constant.value.x, constant.value.y); });
	}
	addConstant(L, TagCFrame, "identity", [&] { pushFrame(L, identityFrame()); });
	lua_setfield(L, -2, "datatypes");

	lua_pushcfunction(L, installVector3, "installVector3");
	lua_setfield(L, -2, "installVector3");
	lua_pushcfunction(L, seededMath, "seededMath");
	lua_setfield(L, -2, "seededMath");
}
