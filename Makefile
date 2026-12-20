# Makefile для игры «Арканоид». Один файл и для Windows, и для Linux.
#
# Windows (PowerShell или cmd, в папке проекта)
#   .make.exe          собрать игру              - outwindowsarkanoid.exe
#   .make.exe run      собрать и запустить
#   .make.exe test     запустить тесты логики (64 бита)
#   .make.exe web      собрать версию для браузера - outwebindex.html
#   .make.exe test32   те же тесты в 32-битном WebAssembly (через Node.js)
#   .make.exe deps     заранее скачать всё нужное (потом можно без интернета)
#   .make.exe clean    удалить папку out
# Linux то же самое, только вместо .make.exe пишем make.
#
# Всё, чего не хватает (SDL3, компилятор gcc, Emscripten), Makefile сам
# скачивает в папку toolchains внутри проекта. В систему ничего не ставится
# папку проекта можно перенести на флешке на другой компьютер.

NAME        = arkanoid
SCRIPT      = scriptsarkanoid.lua
SCRIPT_NAME = arkanoid.lua
SHELL_HTML  = webtemplate.html
OUT         = out

SDL_VER     = 3.2.30
EMSDK_VER   = 4.0.20
W64DEV_VER  = 1.23.0
PY_VER      = 3.13.3

LUA_DIR     = third_partylua
LUA_ALL     = $(wildcard $(LUA_DIR).c)
LUA_LIB     = $(filter-out $(LUA_DIR)lua.c,$(LUA_ALL))
SOURCES     = srcmain.c $(LUA_LIB)
CFLAGS      = -O2 -Wall -Wextra -std=gnu99 -I$(LUA_DIR)

SDL_URL     = httpsgithub.comlibsdl-orgSDLreleasesdownloadrelease-$(SDL_VER)
EMSDK_URL   = httpsgithub.comemscripten-coreemsdkarchiverefstags$(EMSDK_VER)
W64DEV_URL  = httpsgithub.comskeetow64devkitreleasesdownloadv$(W64DEV_VER)w64devkit-$(W64DEV_VER).zip
PY_URL      = httpswww.python.orgftppython$(PY_VER)python-$(PY_VER)-embed-amd64.zip

# Флаги для браузера SDL3 из Emscripten, всё в одном index.html
WEB_SDL     = -sUSE_SDL=3
WEB_FLAGS   = -sSINGLE_FILE=1 -sALLOW_MEMORY_GROWTH=1 
              --embed-file $(SCRIPT)@$(SCRIPT_NAME) --shell-file $(SHELL_HTML)
EMSDK_READY = toolchainsemsdkready.txt

.PHONY all run test test32 web deps clean

ifeq ($(OS),Windows_NT)
# ======================================================================
#  WINDOWS команды выполняет cmd.exe, пути пишем через 
# ======================================================================
SHELL      = cmd.exe
SYS32      = $(if $(SystemRoot),$(SystemRoot),CWindows)System32
CURL       = $(SYS32)curl.exe -L --fail --retry 3 -o
TAR        = $(SYS32)tar.exe -xf
win         = $(subst ,,$1)

# Компилятор (только 64-битный, x86-64) из toolchains, иначе gcc из системы,
# если он 64-битный, иначе скачиваем w64devkit.
# Папку toolchainsw64devkitbin на время сборки ставим первой в PATH
# там лежат не только gcc, но и его помощники (as, ld), которых gcc ищет по PATH.
W64BIN     = $(subst ,,$(CURDIR))toolchainsw64devkitbin
GCC_ENV    = set PATH=$(W64BIN);toolchainsw64devkitbin;%PATH% &&
CC         = gcc
ifeq ($(wildcard toolchainsw64devkitbingcc.exe),)
ifeq ($(findstring x86_64,$(shell gcc -dumpmachine 2NUL)),)
  NEED_GCC = toolchainsw64devkitbingcc.exe
endif
endif

SDL_ARCH   = x86_64-w64-mingw32
SDL_DIR    = toolchainsSDL3-$(SDL_VER)$(SDL_ARCH)
SDL_DLL    = $(SDL_DIR)binSDL3.dll

EMPY       = toolchainsemsdkpython3.13.3_64bitpython.exe
EMCC       = $(EMPY) toolchainsemsdkupstreamemscriptenemcc.py
NODE       = $(call win,$(firstword $(wildcard toolchainsemsdknodebinnode.exe)))
EXE        = $(OUT)windows$(NAME).exe

all $(EXE)

$(EXE) $(SOURCES) $(SCRIPT) $(SDL_DLL) $(NEED_GCC)
	if not exist $(OUT)windows mkdir $(OUT)windows
	$(GCC_ENV) $(CC) $(CFLAGS) -I$(SDL_DIR)include $(SOURCES) -o $@ -L$(SDL_DIR)lib -lSDL3 -mwindows -static-libgcc
	copy Y $(call win,$(SDL_DLL)) $(OUT)windows NUL
	copy Y $(call win,$(SCRIPT)) $(OUT)windows$(SCRIPT_NAME) NUL

run $(EXE)
	$(call win,$(EXE))

# lua.exe из тех же исходников Lua — им запускаются тесты
$(OUT)windowslua.exe $(LUA_ALL) $(NEED_GCC)
	if not exist $(OUT)windows mkdir $(OUT)windows
	$(GCC_ENV) $(CC) -O2 -Wall -std=gnu99 $(LUA_ALL) -o $@ -static-libgcc

# chcp 65001 — чтобы русские буквы в консоли были читаемыми
test $(OUT)windowslua.exe
	chcp 65001 NUL && $(OUT)windowslua.exe testsall.lua

# --- скачивание в toolchains ---
$(SDL_DLL)
	if not exist toolchains mkdir toolchains
	$(CURL) toolchainsSDL3.zip $(SDL_URL)SDL3-devel-$(SDL_VER)-mingw.zip
	$(TAR) toolchainsSDL3.zip -C toolchains
	del toolchainsSDL3.zip

toolchainsw64devkitbingcc.exe
	if not exist toolchains mkdir toolchains
	$(CURL) toolchainsw64devkit.zip $(W64DEV_URL)
	$(TAR) toolchainsw64devkit.zip -C toolchains
	del toolchainsw64devkit.zip

# Python нужен только чтобы запустить установщик Emscripten (emsdk)
toolchainspythonpython.exe
	if not exist toolchainspython mkdir toolchainspython
	$(CURL) toolchainspython.zip $(PY_URL)
	$(TAR) toolchainspython.zip -C toolchainspython
	del toolchainspython.zip

toolchainsemsdkemsdk.py
	if not exist toolchains mkdir toolchains
	$(CURL) toolchainsemsdk.zip $(EMSDK_URL).zip
	$(TAR) toolchainsemsdk.zip -C toolchains
	move toolchainsemsdk-$(EMSDK_VER) toolchainsemsdk NUL
	del toolchainsemsdk.zip

# Ставим Emscripten в toolchainsemsdk и заранее собираем порт SDL3
$(EMSDK_READY) toolchainsemsdkemsdk.py toolchainspythonpython.exe
	toolchainspythonpython.exe toolchainsemsdkemsdk.py install $(EMSDK_VER)
	toolchainspythonpython.exe toolchainsemsdkemsdk.py activate $(EMSDK_VER)
	$(EMCCemcc.py=embuilder.py) build sdl3
	echo ok toolchainsemsdkready.txt

deps $(NEED_GCC) $(SDL_DLL) $(EMSDK_READY)

clean
	if exist $(OUT) rmdir S Q $(OUT)

MKDIR_WEB  = if not exist $(OUT)web mkdir $(OUT)web
MKDIR_OUT  = if not exist $(OUT) mkdir $(OUT)

else
# ======================================================================
#  LINUX
# ======================================================================
CC         = gcc
EXE        = $(OUT)linux$(NAME)

# SDL3 из системы (pkg-config), иначе собираем его в toolchainssdl3-linux
ifeq ($(shell pkg-config --exists sdl3 2devnull && echo yes),yes)
  SDL_CFLAGS = $(shell pkg-config --cflags sdl3)
  SDL_LIBS   = $(shell pkg-config --libs sdl3)
  SDL_LOCAL  =
else
  SDL_CFLAGS = -Itoolchainssdl3-linuxinclude
  SDL_LIBS   = -Ltoolchainssdl3-linuxlib -lSDL3 -Wl,-rpath,'$$ORIGIN'
  SDL_LOCAL  = toolchainssdl3-linuxliblibSDL3.so
endif

EMCC       = toolchainsemsdkupstreamemscriptenemcc
NODE       = $(firstword $(wildcard toolchainsemsdknodebinnode))

all $(EXE)

$(EXE) $(SOURCES) $(SCRIPT) $(SDL_LOCAL)
	mkdir -p $(OUT)linux
	$(CC) $(CFLAGS) -DLUA_USE_POSIX $(SDL_CFLAGS) $(SOURCES) -o $@ $(SDL_LIBS) -lm
	$(if $(SDL_LOCAL),cp -P toolchainssdl3-linuxliblibSDL3.so $(OUT)linux)
	cp $(SCRIPT) $(OUT)linux$(SCRIPT_NAME)

run $(EXE)
	.$(EXE)

$(OUT)lua $(LUA_ALL)
	mkdir -p $(OUT)
	$(CC) -O2 -Wall -std=gnu99 -DLUA_USE_POSIX $(LUA_ALL) -o $@ -lm

test $(OUT)lua
	.$(OUT)lua testsall.lua

# --- скачивание в toolchains ---
toolchainssdl3-linuxliblibSDL3.so
	mkdir -p toolchains
	curl -L --fail --retry 3 -o toolchainsSDL3.tar.gz $(SDL_URL)SDL3-$(SDL_VER).tar.gz
	tar -xzf toolchainsSDL3.tar.gz -C toolchains
	rm toolchainsSDL3.tar.gz
	cmake -S toolchainsSDL3-$(SDL_VER) -B toolchainsSDL3-$(SDL_VER)build 
	      -DCMAKE_BUILD_TYPE=Release -DSDL_TESTS=OFF -DSDL_TEST_LIBRARY=OFF 
	      -DCMAKE_INSTALL_PREFIX=$(CURDIR)toolchainssdl3-linux -DCMAKE_INSTALL_LIBDIR=lib
	cmake --build toolchainsSDL3-$(SDL_VER)build -j4
	cmake --install toolchainsSDL3-$(SDL_VER)build

toolchainsemsdkemsdk.py
	mkdir -p toolchains
	curl -L --fail --retry 3 -o toolchainsemsdk.tar.gz $(EMSDK_URL).tar.gz
	tar -xzf toolchainsemsdk.tar.gz -C toolchains
	rm -rf toolchainsemsdk && mv toolchainsemsdk-$(EMSDK_VER) toolchainsemsdk
	rm toolchainsemsdk.tar.gz

$(EMSDK_READY) toolchainsemsdkemsdk.py
	python3 toolchainsemsdkemsdk.py install $(EMSDK_VER)
	python3 toolchainsemsdkemsdk.py activate $(EMSDK_VER)
	toolchainsemsdkupstreamemscriptenembuilder build sdl3
	echo ok  $@

deps $(SDL_LOCAL) $(EMSDK_READY)

clean
	rm -rf $(OUT)

MKDIR_WEB  = mkdir -p $(OUT)web
MKDIR_OUT  = mkdir -p $(OUT)
endif

# ======================================================================
#  WEB (одинаково для Windows и Linux) один файл index.html,
#  открывается двойным щелчком, без сервера.
# ======================================================================
web $(OUT)webindex.html

$(OUT)webindex.html $(SOURCES) $(SCRIPT) $(SHELL_HTML) $(EMSDK_READY)
	$(MKDIR_WEB)
	$(EMCC) $(CFLAGS) $(SOURCES) -o $@ $(WEB_SDL) $(WEB_FLAGS)

# Тесты в 32-битном WebAssembly testsrun32.c + Lua, запуск через Node.js
$(OUT)lua32.js $(LUA_LIB) testsrun32.c $(SCRIPT) $(wildcard tests.lua) $(EMSDK_READY)
	$(MKDIR_OUT)
	$(EMCC) -O2 -I$(LUA_DIR) testsrun32.c $(LUA_LIB) -o $@ -sEXIT_RUNTIME=1 
	    -sALLOW_MEMORY_GROWTH=1 -sWASM_ASYNC_COMPILATION=0 --embed-file tests --embed-file scripts

test32 $(OUT)lua32.js
	$(NODE) $(OUT)lua32.js
