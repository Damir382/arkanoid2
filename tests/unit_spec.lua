--[[
  unit_spec.lua — модульные тесты логики Арканоида.
  Каждый тест создаёт конкретную ситуацию и проверяет результат.
]]
local t    = require("minitest")
local Game = dofile("scripts/arkanoid.lua")
local it, expect = t.it, t.expect

local IDLE  = {}
local FIRE  = { fire = true }
local DT    = 1 / 60

-- Игра, в которой мяч уже летит
local function flying()
  local w = Game.new_world()
  Game.step(w, DT, FIRE)
  return w
end

t.describe("Модульные тесты: начало игры")

it("в новой игре 60 кирпичей, 3 жизни и 0 очков", function()
  local w = Game.new_world()
  expect(#w.bricks).to_be(60)
  expect(w.lives).to_be(3)
  expect(w.score).to_be(0)
  expect(w.state).to_be("ready")
end)

it("пока не нажат пробел, мяч лежит на ракетке", function()
  local w = Game.new_world()
  for _ = 1, 30 do Game.step(w, DT, { right = true }) end
  expect(w.state).to_be("ready")
  expect(w.ball.y).to_be(Game.PADDLE_Y - Game.BALL)
  expect(w.ball.x).to_be(w.paddle.x + Game.PADDLE_W / 2 - Game.BALL / 2)
end)

it("пробел запускает мяч вверх", function()
  local w = flying()
  expect(w.state).to_be("play")
  expect(w.ball.vy < 0).to_be_true("мяч должен лететь вверх")
end)

t.describe("Модульные тесты: ракетка и стены")

it("ракетка не уезжает за левый край", function()
  local w = Game.new_world()
  for _ = 1, 200 do Game.step(w, DT, { left = true }) end
  expect(w.paddle.x).to_be(0)
end)

it("ракетка не уезжает за правый край", function()
  local w = Game.new_world()
  for _ = 1, 200 do Game.step(w, DT, { right = true }) end
  expect(w.paddle.x).to_be(Game.W - Game.PADDLE_W)
end)

it("мяч отскакивает от левой стены", function()
  local w = flying()
  w.ball.x, w.ball.y, w.ball.vx, w.ball.vy = 2, 300, -300, -10
  Game.step(w, DT, IDLE)
  expect(w.ball.vx > 0).to_be_true()
  expect(w.ball.x >= 0).to_be_true()
end)

it("мяч отскакивает от ракетки вверх", function()
  local w = flying()
  w.paddle.x = 300
  w.ball.x, w.ball.y = 340, Game.PADDLE_Y - Game.BALL - 1
  w.ball.vx, w.ball.vy = 0, 300
  Game.step(w, DT, IDLE)
  expect(w.ball.vy < 0).to_be_true("после ракетки мяч летит вверх")
end)

it("удар краем ракетки отправляет мяч в сторону", function()
  local w = flying()
  w.paddle.x = 300
  w.ball.x, w.ball.y = 300 + Game.PADDLE_W - 4, Game.PADDLE_Y - Game.BALL - 1
  w.ball.vx, w.ball.vy = 0, 300
  Game.step(w, DT, IDLE)
  expect(w.ball.vx > 0).to_be_true("правый край — мяч летит вправо")
end)

t.describe("Модульные тесты: кирпичи, очки, жизни")

it("разбитый кирпич исчезает и даёт очки", function()
  local w = flying()
  local b = w.bricks[#w.bricks]           -- нижний правый кирпич (10 очков)
  w.ball.x, w.ball.y = b.x + 20, b.y + b.h + 1
  w.ball.vx, w.ball.vy = 0, -300
  Game.step(w, DT, IDLE)
  expect(#w.bricks).to_be(59)
  expect(w.score).to_be(10)
  expect(w.ball.vy > 0).to_be_true("мяч отразился вниз")
end)

it("верхний ряд стоит 60 очков, нижний 10", function()
  local w = Game.new_world()
  expect(w.bricks[1].points).to_be(60)
  expect(w.bricks[#w.bricks].points).to_be(10)
end)

it("упавший мяч отнимает жизнь", function()
  local w = flying()
  w.ball.x, w.ball.y, w.ball.vx, w.ball.vy = 10, Game.H - 2, 0, 400
  w.paddle.x = 400
  Game.step(w, DT, IDLE)
  expect(w.lives).to_be(2)
  expect(w.state).to_be("ready")
end)

it("последняя жизнь — GAME OVER", function()
  local w = flying()
  w.lives = 1
  w.ball.x, w.ball.y, w.ball.vx, w.ball.vy = 10, Game.H - 2, 0, 400
  w.paddle.x = 400
  Game.step(w, DT, IDLE)
  expect(w.state).to_be("over")
end)

it("последний кирпич — победа", function()
  local w = flying()
  local last = w.bricks[1]
  w.bricks = { last }
  w.ball.x, w.ball.y = last.x + 20, last.y + last.h + 1
  w.ball.vx, w.ball.vy = 0, -300
  Game.step(w, DT, IDLE)
  expect(w.state).to_be("win")
end)

it("после GAME OVER пробел начинает новую игру", function()
  local w = flying()
  w.state, w.lives, w.score = "over", 0, 500
  Game.step(w, DT, FIRE)
  expect(w.state).to_be("ready")
  expect(w.lives).to_be(3)
  expect(#w.bricks).to_be(60)
end)

t.describe("Модульные тесты: рисование")

it("Game.render рисует все кирпичи, ракетку и мяч", function()
  -- поддельный gfx, который просто считает вызовы
  local rects = 0
  local fake_gfx = {
    clear = function() end,
    rect  = function() rects = rects + 1 end,
    text  = function() end,
  }
  local w = Game.new_world()
  Game.render(w, fake_gfx)
  -- 60 кирпичей + ракетка + мяч + линия под панелью
  expect(rects).to_be(63)
end)

t.describe("Модульные тесты: мышь, касания и выход")

it("ракетка едет за мышью/пальцем", function()
  local w = Game.new_world()
  for _ = 1, 200 do Game.step(w, DT, { pointer_x = 100 }) end
  expect(w.paddle.x).to_be(100 - Game.PADDLE_W / 2)
end)

it("ESC: «До свидания!» 1,5 секунды, затем выход", function()
  local w = flying()
  expect(Game.step(w, DT, { quit = true })).to_be(false)
  expect(w.state).to_be("bye")
  local done, time = false, 0
  while not done and time < 5 do
    done = Game.step(w, 0.05, IDLE)
    time = time + 0.05
  end
  expect(done).to_be_true("игра должна попросить выход")
  expect(math.abs(time - Game.BYE_TIME) < 0.06).to_be_true("прошло " .. time .. " с")
end)
