/*
 * run32.c — запускатор тестов для 32-битной сборки (WebAssembly + Node.js).
 * Делает то же, что команда "lua tests/all.lua".
 */
#include <stdio.h>
#include "lua.h"
#include "lauxlib.h"
#include "lualib.h"

int main(void)
{
    lua_State *L = luaL_newstate();
    int status;

    luaL_openlibs(L);
    status = luaL_dofile(L, "tests/all.lua");
    if (status != LUA_OK) fprintf(stderr, "%s\n", lua_tostring(L, -1));
    lua_close(L);
    return status == LUA_OK ? 0 : 1;
}
