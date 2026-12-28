// rosim host: a tiny command line program that embeds the Luau VM.
//
// It exists so the game's real scripts can run headless, outside Roblox, with the
// two things a stock Luau CLI cannot give us:
//   1. a type-wide metatable for the native `vector` type (this is how Roblox turns
//      `vector` into `Vector3`, with .Magnitude, :Dot() and typeof() == "Vector3");
//   2. per-script environments, so a server and several clients can live in one process.
//
// Everything else (Instances, services, networking) is written in Luau, see ../lib.
//
// Usage: rosim script.luau [args...]
// ROSIM_PROFILE=file rosim ... writes where the time went, one line per call stack: "samples outer;...;inner".

#include "datatypes.h"

#include "lua.h"
#include "lualib.h"
#include "luacode.h"
#include "luacodegen.h"

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <csignal>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <map>
#include <sstream>
#include <string>
#include <sys/time.h>
#include <vector>

namespace fs = std::filesystem;

static bool gCodegenReady = false;
static double gDeadline = 0; // seconds on the steady clock, 0 = no deadline
static double gTimeLimit = 0; // what host.setDeadline was given, to start over after a timeout

static double steadySeconds()
{
	using namespace std::chrono;
	return duration<double>(steady_clock::now().time_since_epoch()).count();
}

// The VM asks for interrupts at every call and loop. A timer switches the callback on once per millisecond, so that
// scripts run at full speed in between.
static lua_Callbacks* gCallbacks = nullptr;
static const char* gProfilePath = nullptr;
static std::map<std::string, int> gSamples;

static void takeSample(lua_State* L, bool isGc)
{
	std::string stack = isGc ? "(garbage collector)" : "";
	lua_Debug ar;
	for (int level = 0; lua_getinfo(L, level, "sln", &ar); ++level)
	{
		std::string frame = std::string(ar.short_src) + ":" + std::to_string(ar.linedefined) + " " + (ar.name ? ar.name : "?");
		if (level == 0 && !isGc)
			frame += " @" + std::to_string(ar.currentline);
		stack = stack.empty() ? frame : frame + ";" + stack;
	}
	gSamples[stack]++;
}

static void writeProfile()
{
	if (!gProfilePath)
		return;
	std::ofstream out(gProfilePath);
	for (const auto& [stack, count] : gSamples)
		out << count << " " << stack << "\n";
}

static void onInterrupt(lua_State* L, int gc)
{
	gCallbacks->interrupt = nullptr;
	if (gProfilePath)
		takeSample(L, gc >= 0);
	if (gc >= 0)
		return;
	if (gDeadline > 0 && steadySeconds() > gDeadline)
	{
		gDeadline = steadySeconds() + gTimeLimit;
		luaL_where(L, 0);
		lua_pushliteral(L, "Script timeout: exhausted allowed execution time");
		lua_concat(L, 2);
		lua_error(L);
	}
}

static void startTimer(lua_State* L)
{
	gCallbacks = lua_callbacks(L);
	gProfilePath = getenv("ROSIM_PROFILE");
	struct sigaction action = {};
	action.sa_handler = [](int) { gCallbacks->interrupt = onInterrupt; };
	action.sa_flags = SA_RESTART;
	sigaction(SIGALRM, &action, nullptr);
	itimerval every = {{0, 1000}, {0, 1000}};
	setitimer(ITIMER_REAL, &every, nullptr);
}

static bool readWholeFile(const std::string& path, std::string& out)
{
	std::ifstream f(path, std::ios::binary);
	if (!f)
		return false;
	std::stringstream ss;
	ss << f.rdbuf();
	out = ss.str();
	return true;
}

// ---------------------------------------------------------------- compile

static int pushCompiled(lua_State* L, const std::string& source, const char* chunkname, int env, bool native, int optimize, int debug, bool overrideTypeof)
{
	static const char* const kDisabled[] = {"typeof", "type", nullptr};
	// Globals whose fields change at run time: the compiler must not read `workspace.Hole` once at load time.
	static const char* const kMutable[] = {"Game", "Workspace", "_G", "game", "host", "plugin", "script", "shared", "workspace", nullptr};

	lua_CompileOptions opts = {};
	opts.optimizationLevel = optimize;
	opts.debugLevel = debug;
	opts.typeInfoLevel = native ? 1 : 0;
	opts.vectorLib = "Vector3";
	opts.vectorCtor = "new";
	opts.vectorType = "Vector3";
	opts.mutableGlobals = kMutable;
	if (overrideTypeof)
		opts.disabledBuiltins = kDisabled;

	// Every client compiles the same scripts, so the result is kept.
	static std::map<std::string, std::string> compiled;
	std::string key = std::to_string(optimize) + std::to_string(debug) + (native ? "n" : "-") + (overrideTypeof ? "t" : "-") + source;
	auto found = compiled.find(key);
	if (found == compiled.end())
	{
		size_t size = 0;
		char* bytecode = luau_compile(source.data(), source.size(), &opts, &size);
		found = compiled.emplace(std::move(key), std::string(bytecode, size)).first;
		free(bytecode);
	}
	int status = luau_load(L, chunkname, found->second.data(), found->second.size(), env);
	if (status == 0 && native && gCodegenReady)
		luau_codegen_compile(L, -1);
	return status;
}

// host.compile(source, chunkname, env?, options?) -> (function | nil, error?)
static int h_compile(lua_State* L)
{
	size_t len = 0;
	const char* src = luaL_checklstring(L, 1, &len);
	const char* chunk = luaL_optstring(L, 2, "=chunk");
	int env = lua_istable(L, 3) ? 3 : 0;
	bool native = false;
	bool overrideTypeof = env != 0;
	int optimize = 2, debug = 1;
	if (lua_istable(L, 4))
	{
		lua_getfield(L, 4, "native");
		native = lua_toboolean(L, -1);
		lua_pop(L, 1);
		lua_getfield(L, 4, "optimize");
		if (lua_isnumber(L, -1))
			optimize = lua_tointeger(L, -1);
		lua_pop(L, 1);
		lua_getfield(L, 4, "debug");
		if (lua_isnumber(L, -1))
			debug = lua_tointeger(L, -1);
		lua_pop(L, 1);
		lua_getfield(L, 4, "overrideTypeof");
		if (lua_isboolean(L, -1))
			overrideTypeof = lua_toboolean(L, -1);
		lua_pop(L, 1);
	}
	std::string source(src, len);
	if (pushCompiled(L, source, chunk, env, native, optimize, debug, overrideTypeof) != 0)
	{
		lua_pushnil(L);
		lua_insert(L, -2);
		return 2;
	}
	return 1;
}

// host.markSafeEnv(env): lets the VM use fast paths for globals in this table.
// Only valid when the table holds the real builtins and is never changed afterwards.
static int h_markSafeEnv(lua_State* L)
{
	luaL_checktype(L, 1, LUA_TTABLE);
	lua_setsafeenv(L, 1, true);
	return 0;
}

static int h_setVectorMetatable(lua_State* L)
{
	luaL_checktype(L, 1, LUA_TTABLE);
	lua_pushvector(L, 0.0f, 0.0f, 0.0f);
	lua_pushvalue(L, 1);
	lua_setmetatable(L, -2);
	lua_pop(L, 1);
	return 0;
}

// host.userdata(metatable): an empty userdata object. Everything about it, including what typeof() says (__type), comes
// from the metatable, which scripts can neither see nor change.
static int h_userdata(lua_State* L)
{
	luaL_checktype(L, 1, LUA_TTABLE);
	lua_newuserdata(L, 0);
	lua_pushvalue(L, 1);
	lua_setmetatable(L, -2);
	return 1;
}

// host.setDeadline(seconds?): raise an error in whatever Luau code is still running after that long, and again after the
// same time for as long as the deadline is not moved or removed
static int h_setDeadline(lua_State* L)
{
	gTimeLimit = luaL_optnumber(L, 1, 0);
	gDeadline = gTimeLimit > 0 ? steadySeconds() + gTimeLimit : 0;
	return 0;
}

// host.functionEnv(fn): the environment table of a function. Unlike getfenv it leaves the fast paths of that
// environment alone.
static int h_functionEnv(lua_State* L)
{
	luaL_checktype(L, 1, LUA_TFUNCTION);
	lua_getfenv(L, 1);
	return 1;
}

// ---------------------------------------------------------------- files

static int h_readFile(lua_State* L)
{
	std::string out;
	const char* path = luaL_checkstring(L, 1);
	if (!readWholeFile(path, out))
		luaL_error(L, "cannot read file: %s", path);
	lua_pushlstring(L, out.data(), out.size());
	return 1;
}

static int h_writeFile(lua_State* L)
{
	const char* path = luaL_checkstring(L, 1);
	size_t len = 0;
	const char* data = luaL_checklstring(L, 2, &len);
	fs::path p(path);
	std::error_code ec;
	if (p.has_parent_path())
		fs::create_directories(p.parent_path(), ec);
	std::ofstream f(path, std::ios::binary);
	if (!f)
		luaL_error(L, "cannot write file: %s", path);
	f.write(data, (std::streamsize)len);
	return 0;
}

static int h_exists(lua_State* L)
{
	std::error_code ec;
	lua_pushboolean(L, fs::exists(luaL_checkstring(L, 1), ec));
	return 1;
}

static int h_isDir(lua_State* L)
{
	std::error_code ec;
	lua_pushboolean(L, fs::is_directory(luaL_checkstring(L, 1), ec));
	return 1;
}

static int h_listDir(lua_State* L)
{
	std::vector<std::string> names;
	std::error_code ec;
	for (auto& e : fs::directory_iterator(luaL_checkstring(L, 1), ec))
		names.push_back(e.path().filename().string());
	std::sort(names.begin(), names.end());
	lua_createtable(L, (int)names.size(), 0);
	for (size_t i = 0; i < names.size(); ++i)
	{
		lua_pushlstring(L, names[i].data(), names[i].size());
		lua_rawseti(L, -2, (int)i + 1);
	}
	return 1;
}

static int h_exit(lua_State* L)
{
	fflush(stdout);
	fflush(stderr);
	writeProfile();
	_Exit((int)luaL_optinteger(L, 1, 0));
}

static int h_write(lua_State* L)
{
	size_t len = 0;
	const char* s = luaL_checklstring(L, 1, &len);
	fwrite(s, 1, len, stdout);
	return 0;
}

static int h_writeErr(lua_State* L)
{
	size_t len = 0;
	const char* s = luaL_checklstring(L, 1, &len);
	fwrite(s, 1, len, stderr);
	return 0;
}

static int h_getenv(lua_State* L)
{
	const char* v = getenv(luaL_checkstring(L, 1));
	if (v)
		lua_pushstring(L, v);
	else
		lua_pushnil(L);
	return 1;
}

// ---------------------------------------------------------------- JSON

struct JsonParser
{
	lua_State* L;
	const char* p;
	const char* end;

	[[noreturn]] void fail(const char* msg)
	{
		luaL_error(L, "JSON: %s at byte %d", msg, (int)(end - p));
		abort();
	}
	void ws()
	{
		while (p < end && (*p == ' ' || *p == '\n' || *p == '\t' || *p == '\r'))
			++p;
	}
	static void utf8(std::string& s, unsigned c)
	{
		if (c < 0x80)
			s += (char)c;
		else if (c < 0x800)
		{
			s += (char)(0xC0 | (c >> 6));
			s += (char)(0x80 | (c & 0x3F));
		}
		else if (c < 0x10000)
		{
			s += (char)(0xE0 | (c >> 12));
			s += (char)(0x80 | ((c >> 6) & 0x3F));
			s += (char)(0x80 | (c & 0x3F));
		}
		else
		{
			s += (char)(0xF0 | (c >> 18));
			s += (char)(0x80 | ((c >> 12) & 0x3F));
			s += (char)(0x80 | ((c >> 6) & 0x3F));
			s += (char)(0x80 | (c & 0x3F));
		}
	}
	unsigned hex4()
	{
		if (end - p < 4)
			fail("bad unicode escape");
		unsigned v = 0;
		for (int i = 0; i < 4; ++i)
		{
			char c = *p++;
			v <<= 4;
			if (c >= '0' && c <= '9')
				v |= c - '0';
			else if (c >= 'a' && c <= 'f')
				v |= c - 'a' + 10;
			else if (c >= 'A' && c <= 'F')
				v |= c - 'A' + 10;
			else
				fail("bad unicode escape");
		}
		return v;
	}
	void parseString(std::string& s)
	{
		++p; // opening quote
		while (true)
		{
			if (p >= end)
				fail("unterminated string");
			char c = *p++;
			if (c == '"')
				return;
			if (c != '\\')
			{
				s += c;
				continue;
			}
			if (p >= end)
				fail("unterminated escape");
			c = *p++;
			switch (c)
			{
			case 'n': s += '\n'; break;
			case 't': s += '\t'; break;
			case 'r': s += '\r'; break;
			case 'b': s += '\b'; break;
			case 'f': s += '\f'; break;
			case 'u':
			{
				unsigned u = hex4();
				if (u >= 0xD800 && u < 0xDC00 && end - p >= 6 && p[0] == '\\' && p[1] == 'u')
				{
					p += 2;
					unsigned lo = hex4();
					u = 0x10000 + ((u - 0xD800) << 10) + (lo - 0xDC00);
				}
				utf8(s, u);
				break;
			}
			default: s += c;
			}
		}
	}
	void value()
	{
		luaL_checkstack(L, 8, "JSON nesting");
		ws();
		if (p >= end)
			fail("unexpected end");
		if (*p == '{')
		{
			++p;
			lua_newtable(L);
			ws();
			if (p < end && *p == '}')
			{
				++p;
				return;
			}
			while (true)
			{
				ws();
				if (p >= end || *p != '"')
					fail("expected key");
				std::string k;
				parseString(k);
				ws();
				if (p >= end || *p != ':')
					fail("expected ':'");
				++p;
				lua_pushlstring(L, k.data(), k.size());
				value();
				lua_rawset(L, -3);
				ws();
				if (p < end && *p == ',')
				{
					++p;
					continue;
				}
				if (p < end && *p == '}')
				{
					++p;
					return;
				}
				fail("expected ',' or '}'");
			}
		}
		if (*p == '[')
		{
			++p;
			lua_newtable(L);
			ws();
			if (p < end && *p == ']')
			{
				++p;
				return;
			}
			int i = 1;
			while (true)
			{
				value();
				lua_rawseti(L, -2, i++);
				ws();
				if (p < end && *p == ',')
				{
					++p;
					continue;
				}
				if (p < end && *p == ']')
				{
					++p;
					return;
				}
				fail("expected ',' or ']'");
			}
		}
		if (*p == '"')
		{
			std::string s;
			parseString(s);
			lua_pushlstring(L, s.data(), s.size());
			return;
		}
		if (end - p >= 4 && !strncmp(p, "true", 4))
		{
			p += 4;
			lua_pushboolean(L, 1);
			return;
		}
		if (end - p >= 5 && !strncmp(p, "false", 5))
		{
			p += 5;
			lua_pushboolean(L, 0);
			return;
		}
		if (end - p >= 4 && !strncmp(p, "null", 4))
		{
			p += 4;
			lua_pushnil(L);
			return;
		}
		char* q = nullptr;
		double d = strtod(p, &q);
		if (q == p)
			fail("unexpected character");
		p = q;
		lua_pushnumber(L, d);
	}
};

static int h_jsonDecode(lua_State* L)
{
	size_t len = 0;
	const char* s = luaL_checklstring(L, 1, &len);
	JsonParser j{L, s, s + len};
	j.value();
	j.ws();
	if (j.p != j.end)
		j.fail("trailing data");
	return 1;
}

static void jsonString(std::string& out, const char* s, size_t n)
{
	out += '"';
	for (size_t i = 0; i < n; ++i)
	{
		unsigned char c = (unsigned char)s[i];
		switch (c)
		{
		case '"': out += "\\\""; break;
		case '\\': out += "\\\\"; break;
		case '\n': out += "\\n"; break;
		case '\r': out += "\\r"; break;
		case '\t': out += "\\t"; break;
		default:
			if (c < 0x20)
			{
				char b[8];
				snprintf(b, sizeof b, "\\u%04x", c);
				out += b;
			}
			else
				out += (char)c;
		}
	}
	out += '"';
}

static void jsonEncodeValue(lua_State* L, int idx, std::string& out, int depth)
{
	if (depth > 200)
		luaL_error(L, "JSON: table nested too deeply (cycle?)");
	luaL_checkstack(L, 8, "JSON nesting");
	idx = lua_absindex(L, idx);
	switch (lua_type(L, idx))
	{
	case LUA_TNIL: out += "null"; break;
	case LUA_TBOOLEAN: out += lua_toboolean(L, idx) ? "true" : "false"; break;
	case LUA_TNUMBER:
	{
		double d = lua_tonumber(L, idx);
		if (std::isnan(d) || std::isinf(d))
		{
			out += "0";
			break;
		}
		char b[40];
		if (d == std::floor(d) && std::fabs(d) < 1e15)
			snprintf(b, sizeof b, "%.0f", d);
		else
			snprintf(b, sizeof b, "%.17g", d);
		out += b;
		break;
	}
	case LUA_TSTRING:
	{
		size_t n = 0;
		const char* s = lua_tolstring(L, idx, &n);
		jsonString(out, s, n);
		break;
	}
	case LUA_TVECTOR:
	{
		const float* v = lua_tovector(L, idx);
		char b[96];
		snprintf(b, sizeof b, "[%.9g,%.9g,%.9g]", v[0], v[1], v[2]);
		out += b;
		break;
	}
	case LUA_TTABLE:
	{
		int n = lua_objlen(L, idx);
		bool isArray = n > 0;
		if (!isArray)
		{
			lua_pushnil(L);
			if (lua_next(L, idx))
				lua_pop(L, 2);
			else
			{
				out += "[]";
				break;
			}
		}
		if (isArray)
		{
			out += '[';
			for (int i = 1; i <= n; ++i)
			{
				if (i > 1)
					out += ',';
				lua_rawgeti(L, idx, i);
				jsonEncodeValue(L, -1, out, depth + 1);
				lua_pop(L, 1);
			}
			out += ']';
		}
		else
		{
			out += '{';
			bool first = true;
			lua_pushnil(L);
			while (lua_next(L, idx))
			{
				if (!first)
					out += ',';
				first = false;
				if (lua_type(L, -2) == LUA_TSTRING)
				{
					size_t k = 0;
					const char* s = lua_tolstring(L, -2, &k);
					jsonString(out, s, k);
				}
				else
				{
					lua_pushvalue(L, -2);
					size_t k = 0;
					const char* s = luaL_tolstring(L, -1, &k);
					jsonString(out, s, k);
					lua_pop(L, 2);
				}
				out += ':';
				jsonEncodeValue(L, -1, out, depth + 1);
				lua_pop(L, 1);
			}
			out += '}';
		}
		break;
	}
	default:
		luaL_error(L, "JSON: cannot encode a %s", luaL_typename(L, idx));
	}
}

static int h_jsonEncode(lua_State* L)
{
	std::string out;
	jsonEncodeValue(L, 1, out, 0);
	lua_pushlstring(L, out.data(), out.size());
	return 1;
}

static const luaL_Reg kHost[] = {
	{"compile", h_compile},
	{"markSafeEnv", h_markSafeEnv},
	{"setVectorMetatable", h_setVectorMetatable},
	{"userdata", h_userdata},
	{"functionEnv", h_functionEnv},
	{"setDeadline", h_setDeadline},
	{"readFile", h_readFile},
	{"writeFile", h_writeFile},
	{"exists", h_exists},
	{"isDir", h_isDir},
	{"listDir", h_listDir},
	{"write", h_write},
	{"writeErr", h_writeErr},
	{"getenv", h_getenv},
	{"jsonDecode", h_jsonDecode},
	{"jsonEncode", h_jsonEncode},
	{"exit", h_exit},
	{nullptr, nullptr},
};

int main(int argc, char** argv)
{
	if (argc < 2)
	{
		fprintf(stderr, "usage: rosim script.luau [args...]\n");
		return 2;
	}

	std::string source;
	if (!readWholeFile(argv[1], source))
	{
		fprintf(stderr, "rosim: cannot read %s\n", argv[1]);
		return 2;
	}

	lua_State* L = luaL_newstate();
	luaL_openlibs(L);
	if (luau_codegen_supported() && !getenv("ROSIM_NO_JIT"))
	{
		luau_codegen_create(L);
		gCodegenReady = true;
	}
	startTimer(L);

	lua_newtable(L);
	for (const luaL_Reg* r = kHost; r->name; ++r)
	{
		lua_pushcfunction(L, r->func, r->name);
		lua_setfield(L, -2, r->name);
	}
	registerDatatypes(L);
	lua_createtable(L, argc - 2, 0);
	for (int i = 2; i < argc; ++i)
	{
		lua_pushstring(L, argv[i]);
		lua_rawseti(L, -2, i - 1);
	}
	lua_setfield(L, -2, "args");
	lua_pushstring(L, argv[1]);
	lua_setfield(L, -2, "script");
	lua_pushboolean(L, gCodegenReady);
	lua_setfield(L, -2, "native");
	lua_setglobal(L, "host");

	std::string chunk = std::string("@") + argv[1];
	lua_State* T = lua_newthread(L);
	int status = pushCompiled(T, source, chunk.c_str(), 0, false, 1, 2, false);
	if (status == 0)
		status = lua_resume(T, nullptr, 0);
	if (status != 0 && status != LUA_YIELD)
	{
		const char* msg = lua_tostring(T, -1);
		fflush(stdout);
		fprintf(stderr, "rosim: %s\n%s", msg ? msg : "(error object is not a string)", lua_debugtrace(T));
		fflush(stderr);
		_Exit(1);
	}
	fflush(stdout);
	writeProfile();
	_Exit(0);
}
