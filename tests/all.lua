--[[
  all.lua — запустить все тесты. Запуск из корня проекта:
      make test            (64 бита, обычный компьютер)
      make test32          (32 бита, WebAssembly через Node.js)
      lua tests/all.lua    (любым Lua 5.4)
]]
package.path = "tests/?.lua;" .. package.path

local t = require("minitest")

-- size_t: 8 байт на 64-битной платформе, 4 байта на 32-битной
print("Тесты Арканоида. Платформа: " .. (#string.pack("T", 0) * 8) .. " бит")

dofile("tests/unit_spec.lua")
dofile("tests/property_spec.lua")

if not t.report() then os.exit(1) end
