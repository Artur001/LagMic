#pragma once

#include "lua.h"

// Registers the native value types and adds `datatypes`, `installVector3` and `seededMath` to the table on top of the stack.
void registerDatatypes(lua_State* L);
