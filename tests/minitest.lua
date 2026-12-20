--[[
  minitest.lua — мини-фреймворк для тестов (написан сами, без библиотек).

    describe(title)                — заголовок группы тестов
    it(name, fn)                   — один модульный тест
    for_all(name, cases, fn)       — property-based тест: fn(rng_seed) для cases случайных случаев
    expect(value).to_be(x)         — проверка на равенство
    expect(cond).to_be_true()      — проверка условия
    report()                       — итог: true, если всё прошло
]]

local M = { ok = 0, bad = 0 }

function M.describe(title)
  print("\n" .. title)
end

function M.it(name, fn)
  local fine, err = pcall(fn)
  if fine then
    M.ok = M.ok + 1
    print("   + " .. name)
  else
    M.bad = M.bad + 1
    print("   - " .. name .. "\n       ОШИБКА: " .. tostring(err))
  end
end

function M.for_all(name, cases, fn)
  for case = 1, cases do
    local seed = 7000 + case
    math.randomseed(seed)
    local fine, err = pcall(fn, seed)
    if not fine then
      M.bad = M.bad + 1
      print("   - " .. name .. "\n       ОШИБКА в случае seed=" .. seed .. ": " .. tostring(err))
      return
    end
  end
  M.ok = M.ok + 1
  print("   + " .. name .. "   [" .. cases .. " случайных игр]")
end

function M.expect(value)
  return {
    to_be = function(expected)
      if value ~= expected then
        error("ожидалось " .. tostring(expected) .. ", получено " .. tostring(value), 2)
      end
    end,
    to_be_true = function(message)
      if not value then error(message or "условие не выполнено", 2) end
    end,
  }
end

function M.report()
  print(("\nРезультат: успешно %d, с ошибкой %d"):format(M.ok, M.bad))
  return M.bad == 0
end

return M
