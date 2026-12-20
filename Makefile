# Makefile для игры «Арканоид». Один файл и для Windows, и для Linux.
#
# Windows (PowerShell или cmd, в папке проекта):
#   .\make.exe          собрать игру              -> out\windows\arkanoid.exe
#   .\make.exe run      собрать и запустить
#   .\make.exe test     запустить тесты логики (64 бита)
#   .\make.exe web      собрать версию для браузера -> out\web\index.html
#   .\make.exe test32   те же тесты в 32-битном WebAssembly (через Node.js)
#   .\make.exe deps     заранее скачать всё нужное (потом можно без интернета)
#   .\make.exe clean    удалить папку out
# Linux: то же самое, только вместо .\make.exe пишем make.
#
# Всё, чего не хватает (SDL3, компилятор gcc, Emscripten), Makefile сам
# скачивает в папку toolchains внутри проекта. В систему ничего не ставится:
# папку проекта можно перенести на флешке на другой компьютер.

NAME        = arkanoid
SCRIPT      = scripts/arkanoid.lua
SCRIPT_NAME = arkanoid.lua
SHELL_HTML  = web/template.html
OUT         = out

SDL_VER     = 3.2.30
EMSDK_VER   = 4.0.20
W64DEV_VER  = 1.23.0
PY_VER      = 3.13.3

LUA_DIR     = third_party/lua
LUA_ALL     = $(wildcard $(LUA_DIR)/*.c)
LUA_LIB     = $(filter-out $(LUA_DIR)/lua.c,$(LUA_ALL))
SOURCES     = src/main.c $(LUA_LIB)
CFLAGS      = -O2 -Wall -Wextra -std=gnu99 -I$(LUA_DIR)

SDL_URL     = https://github.com/libsdl-org/SDL/releases/download/release-$(SDL_VER)
EMSDK_URL   = https://github.com/emscripten-core/emsdk/archive/refs/tags/$(EMSDK_VER)
W64DEV_URL  = https://github.com/skeeto/w64devkit/releases/download/v$(W64DEV_VER)/w64devkit-$(W64DEV_VER).zip
PY_URL      = https://www.python.org/ftp/python/$(PY_VER)/python-$(PY_VER)-embed-amd64.zip

# Флаги для браузера: SDL3 из Emscripten, всё в одном index.html
WEB_SDL     = -sUSE_SDL=3
WEB_FLAGS   = -sSINGLE_FILE=1 -sALLOW_MEMORY_GROWTH=1 --embed-file $(SCRIPT)@$(SCRIPT_NAME) --shell-file $(SHELL_HTML)
EMSDK_READY = toolchains/emsdk/ready.txt

.PHONY: all run test test32 web deps clean

ifeq ($(OS),Windows_NT)
# ======================================================================
#  WINDOWS: команды выполняет cmd.exe, пути пишем через обратную черту
# ======================================================================
SHELL      := cmd.exe
SYS32      := $(if $(SystemRoot),$(SystemRoot),C:\Windows)\System32
CURL       := $(SYS32)\curl.exe -L --fail --retry 3 -o
TAR        := $(SYS32)\tar.exe -xf
win         = $(subst /,\,$1)

# Компилятор (только 64-битный, x86-64): из toolchains, иначе gcc из системы,
# если он 64-битный, иначе скачиваем w64devkit.
# Папку toolchains\w64devkit\bin на время сборки ставим первой в PATH:
# там лежат не только gcc, но и его помощники (as, ld), которых gcc ищет по PATH.
W64BIN     := $(subst /,\,$(CURDIR))\toolchains\w64devkit\bin
GCC_ENV    := set "PATH=$(W64BIN);toolchains\w64devkit\bin;%PATH%" &&
CC         := gcc
ifeq ($(wildcard toolchains/w64devkit/bin/gcc.exe),)
ifeq ($(findstring x86_64,$(shell gcc -dumpmachine 2>NUL)),)
  NEED_GCC := toolchains/w64devkit/bin/gcc.exe
endif
endif

SDL_ARCH   = x86_64-w64-mingw32
SDL_DIR    = toolchains/SDL3-$(SDL_VER)/$(SDL_ARCH)
SDL_DLL    = $(SDL_DIR)/bin/SDL3.dll

EMPY       = toolchains\emsdk\python\3.13.3_64bit\python.exe
EMCC       = $(EMPY) toolchains\emsdk\upstream\emscripten\emcc.py
NODE       = $(call win,$(firstword $(wildcard toolchains/emsdk/node/*/bin/node.exe)))
EXE        = $(OUT)/windows/$(NAME).exe

all: $(EXE)

$(EXE): $(SOURCES) $(SCRIPT) $(SDL_DLL) $(NEED_GCC)
	if not exist $(OUT)\windows mkdir $(OUT)\windows
	$(GCC_ENV) $(CC) $(CFLAGS) -I$(SDL_DIR)/include $(SOURCES) -o $@ -L$(SDL_DIR)/lib -lSDL3 -mwindows -static-libgcc
	copy /Y $(call win,$(SDL_DLL)) $(OUT)\windows\ >NUL
	copy /Y $(call win,$(SCRIPT)) $(OUT)\windows\$(SCRIPT_NAME) >NUL

run: $(EXE)
	$(call win,$(EXE))

# lua.exe из тех же исходников Lua — им запускаются тесты
$(OUT)/windows/lua.exe: $(LUA_ALL) $(NEED_GCC)
	if not exist $(OUT)\windows mkdir $(OUT)\windows
	$(GCC_ENV) $(CC) -O2 -Wall -std=gnu99 $(LUA_ALL) -o $@ -static-libgcc

# chcp 65001 — чтобы русские буквы в консоли были читаемыми
test: $(OUT)/windows/lua.exe
	chcp 65001 >NUL && $(OUT)\windows\lua.exe tests\all.lua

# --- скачивание в toolchains ---
$(SDL_DLL):
	if not exist toolchains mkdir toolchains
	$(CURL) toolchains\SDL3.zip $(SDL_URL)/SDL3-devel-$(SDL_VER)-mingw.zip
	$(TAR) toolchains\SDL3.zip -C toolchains
	del toolchains\SDL3.zip

toolchains/w64devkit/bin/gcc.exe:
	if not exist toolchains mkdir toolchains
	$(CURL) toolchains\w64devkit.zip $(W64DEV_URL)
	$(TAR) toolchains\w64devkit.zip -C toolchains
	del toolchains\w64devkit.zip

# Python нужен только чтобы запустить установщик Emscripten (emsdk)
toolchains/python/python.exe:
	if not exist toolchains\python mkdir toolchains\python
	$(CURL) toolchains\python.zip $(PY_URL)
	$(TAR) toolchains\python.zip -C toolchains\python
	del toolchains\python.zip

toolchains/emsdk/emsdk.py:
	if not exist toolchains mkdir toolchains
	$(CURL) toolchains\emsdk.zip $(EMSDK_URL).zip
	$(TAR) toolchains\emsdk.zip -C toolchains
	move toolchains\emsdk-$(EMSDK_VER) toolchains\emsdk >NUL
	del toolchains\emsdk.zip

# Ставим Emscripten в toolchains\emsdk и заранее собираем порт SDL3
$(EMSDK_READY): toolchains/emsdk/emsdk.py toolchains/python/python.exe
	toolchains\python\python.exe toolchains\emsdk\emsdk.py install $(EMSDK_VER)
	toolchains\python\python.exe toolchains\emsdk\emsdk.py activate $(EMSDK_VER)
	$(EMCC:emcc.py=embuilder.py) build sdl3
	echo ok> toolchains\emsdk\ready.txt

deps: $(NEED_GCC) $(SDL_DLL) $(EMSDK_READY)

clean:
	if exist $(OUT) rmdir /S /Q $(OUT)

MKDIR_WEB  = if not exist $(OUT)\web mkdir $(OUT)\web
MKDIR_OUT  = if not exist $(OUT) mkdir $(OUT)

else
# ======================================================================
#  LINUX
# ======================================================================
CC         = gcc
EXE        = $(OUT)/linux/$(NAME)

# SDL3 из системы (pkg-config), иначе собираем его в toolchains/sdl3-linux
ifeq ($(shell pkg-config --exists sdl3 2>/dev/null && echo yes),yes)
  SDL_CFLAGS := $(shell pkg-config --cflags sdl3)
  SDL_LIBS   := $(shell pkg-config --libs sdl3)
  SDL_LOCAL  :=
else
  SDL_CFLAGS := -Itoolchains/sdl3-linux/include
  SDL_LIBS   := -Ltoolchains/sdl3-linux/lib -lSDL3 -Wl,-rpath,'$$ORIGIN'
  SDL_LOCAL  := toolchains/sdl3-linux/lib/libSDL3.so
endif

EMCC       = toolchains/emsdk/upstream/emscripten/emcc
NODE       = $(firstword $(wildcard toolchains/emsdk/node/*/bin/node))

all: $(EXE)

$(EXE): $(SOURCES) $(SCRIPT) $(SDL_LOCAL)
	mkdir -p $(OUT)/linux
	$(CC) $(CFLAGS) -DLUA_USE_POSIX $(SDL_CFLAGS) $(SOURCES) -o $@ $(SDL_LIBS) -lm
	$(if $(SDL_LOCAL),cp -P toolchains/sdl3-linux/lib/libSDL3.so* $(OUT)/linux/)
	cp $(SCRIPT) $(OUT)/linux/$(SCRIPT_NAME)

run: $(EXE)
	./$(EXE)

$(OUT)/lua: $(LUA_ALL)
	mkdir -p $(OUT)
	$(CC) -O2 -Wall -std=gnu99 -DLUA_USE_POSIX $(LUA_ALL) -o $@ -lm

test: $(OUT)/lua
	./$(OUT)/lua tests/all.lua

# --- скачивание в toolchains ---
toolchains/sdl3-linux/lib/libSDL3.so:
	mkdir -p toolchains
	curl -L --fail --retry 3 -o toolchains/SDL3.tar.gz $(SDL_URL)/SDL3-$(SDL_VER).tar.gz
	tar -xzf toolchains/SDL3.tar.gz -C toolchains
	rm toolchains/SDL3.tar.gz
	cmake -S toolchains/SDL3-$(SDL_VER) -B toolchains/SDL3-$(SDL_VER)/build -DCMAKE_BUILD_TYPE=Release -DSDL_TESTS=OFF -DSDL_TEST_LIBRARY=OFF -DCMAKE_INSTALL_PREFIX=$(CURDIR)/toolchains/sdl3-linux -DCMAKE_INSTALL_LIBDIR=lib
	cmake --build toolchains/SDL3-$(SDL_VER)/build -j4
	cmake --install toolchains/SDL3-$(SDL_VER)/build

toolchains/emsdk/emsdk.py:
	mkdir -p toolchains
	curl -L --fail --retry 3 -o toolchains/emsdk.tar.gz $(EMSDK_URL).tar.gz
	tar -xzf toolchains/emsdk.tar.gz -C toolchains
	rm -rf toolchains/emsdk && mv toolchains/emsdk-$(EMSDK_VER) toolchains/emsdk
	rm toolchains/emsdk.tar.gz

$(EMSDK_READY): toolchains/emsdk/emsdk.py
	python3 toolchains/emsdk/emsdk.py install $(EMSDK_VER)
	python3 toolchains/emsdk/emsdk.py activate $(EMSDK_VER)
	toolchains/emsdk/upstream/emscripten/embuilder build sdl3
	echo ok > $@

deps: $(SDL_LOCAL) $(EMSDK_READY)

clean:
	rm -rf $(OUT)

MKDIR_WEB  = mkdir -p $(OUT)/web
MKDIR_OUT  = mkdir -p $(OUT)
endif

# ======================================================================
#  WEB (одинаково для Windows и Linux): один файл index.html,
#  открывается двойным щелчком, без сервера.
# ======================================================================
web: $(OUT)/web/index.html

$(OUT)/web/index.html: $(SOURCES) $(SCRIPT) $(SHELL_HTML) $(EMSDK_READY)
	$(MKDIR_WEB)
	$(EMCC) $(CFLAGS) $(SOURCES) -o $@ $(WEB_SDL) $(WEB_FLAGS)

# Тесты в 32-битном WebAssembly: tests/run32.c + Lua, запуск через Node.js
$(OUT)/lua32.js: $(LUA_LIB) tests/run32.c $(SCRIPT) $(wildcard tests/*.lua) $(EMSDK_READY)
	$(MKDIR_OUT)
	$(EMCC) -O2 -I$(LUA_DIR) tests/run32.c $(LUA_LIB) -o $@ -sEXIT_RUNTIME=1 -sALLOW_MEMORY_GROWTH=1 -sWASM_ASYNC_COMPILATION=0 --embed-file tests --embed-file scripts

test32: $(OUT)/lua32.js
	$(NODE) $(OUT)/lua32.js
