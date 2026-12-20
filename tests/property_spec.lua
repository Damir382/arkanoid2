--[[
  property_spec.lua — property-based тестирование.

  Мы не придумываем ситуации руками. Компьютер сам играет сотни случайных
  игр: жмёт случайные кнопки, кадры идут со случайной длительностью.
  После каждого кадра проверяем СВОЙСТВА — правила, которые должны быть
  верны всегда:

    1. мяч не вылетает за левую, правую и верхнюю стену;
    2. ракетка всегда внутри поля;
    3. кирпичей никогда не становится больше;
    4. счёт = сумма очков разбитых кирпичей (ни одного «лишнего» очка);
    5. жизни не растут и не бывают меньше нуля (в пределах одной игры);
    6. скорость мяча не больше максимальной;
    7. игра сама не закрывается, пока не нажат ESC.

  Если свойство нарушится — печатается seed, по которому ошибку можно повторить.
]]
local t    = require("minitest")
local Game = dofile("scripts/arkanoid.lua")

local GAMES  = 150
local FRAMES = 4000
local ALL_POINTS = Game.total_points()

-- генераторы случайных данных
local function random_keys()
  local k = {
    left  = math.random() < 0.45,
    right = math.random() < 0.45,
    fire  = math.random() < 0.05,
  }
  -- иногда управляем мышью: указатель может быть и за краем окна
  if math.random() < 0.3 then
    k.pointer_x = math.random(-100, Game.W + 100)
  end
  return k
end

local function random_dt()
  local r = math.random()
  if r < 0.05 then return 0 end
  if r < 0.08 then return 0.5 end      -- «лаг» — больше лимита
  return math.random() * 0.035
end

-- Сыграть случайную игру, после каждого кадра вызвать проверку
local function random_game(check)
  local w = Game.new_world()
  for frame = 1, FRAMES do
    local before = { bricks = #w.bricks, lives = w.lives, state = w.state }
    local done = Game.step(w, random_dt(), random_keys())
    check(w, before, frame, done)
  end
end

local function sum_remaining(w)
  local s = 0
  for _, b in ipairs(w.bricks) do s = s + b.points end
  return s
end

t.describe("Property-based тесты")

t.for_all("мяч всегда внутри поля", GAMES, function()
  random_game(function(w, _, f)
    local b = w.ball
    assert(b.x >= 0 and b.x <= Game.W - Game.BALL, "кадр " .. f .. ": x=" .. b.x)
    assert(b.y >= 0 and b.y <= Game.H, "кадр " .. f .. ": y=" .. b.y)
  end)
end)

t.for_all("ракетка всегда внутри поля", GAMES, function()
  random_game(function(w, _, f)
    local x = w.paddle.x
    assert(x >= 0 and x <= Game.W - Game.PADDLE_W, "кадр " .. f .. ": x=" .. x)
  end)
end)

t.for_all("кирпичей не становится больше", GAMES, function()
  random_game(function(w, before, f)
    if before.state ~= "over" and before.state ~= "win" then
      assert(#w.bricks <= before.bricks, "кадр " .. f)
    end
  end)
end)

t.for_all("счёт = сумма очков разбитых кирпичей", GAMES, function()
  random_game(function(w, _, f)
    assert(w.score == ALL_POINTS - sum_remaining(w),
      "кадр " .. f .. ": счёт " .. w.score)
  end)
end)

t.for_all("жизни не растут и не меньше нуля", GAMES, function()
  random_game(function(w, before, f)
    assert(w.lives >= 0, "кадр " .. f .. ": жизней " .. w.lives)
    if before.state ~= "over" and before.state ~= "win" then
      assert(w.lives <= before.lives, "кадр " .. f .. ": жизни выросли")
    end
  end)
end)

t.for_all("скорость мяча не больше максимальной", GAMES, function()
  random_game(function(w, _, f)
    local v = math.sqrt(w.ball.vx ^ 2 + w.ball.vy ^ 2)
    assert(v <= Game.BALL_MAX + 1e-6, "кадр " .. f .. ": скорость " .. v)
  end)
end)

t.for_all("без ESC игра сама не закрывается", GAMES, function()
  random_game(function(_, _, f, done)
    assert(not done, "кадр " .. f .. ": игра попросила выход")
  end)
end)
