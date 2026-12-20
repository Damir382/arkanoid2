--[[
  arkanoid.lua — игровая логика «Арканоида» (модуль Lua).

  Ядро на C загружает этот файл и получает таблицу Game.
  Потом каждый кадр вызывает:
      Game.update(dt, keys)   -- вернуть true = игру пора закрыть
      Game.draw(gfx)          -- gfx = { clear, rect, text } — рисование на C
  keys = { left, right, fire, quit, pointer_x }:
      left / right — зажаты A/D или стрелки,
      fire         — ПРОБЕЛ/ENTER, щелчок мыши или касание,
      quit         — нажат ESC,
      pointer_x    — где мышь или палец по горизонтали (nil, если не двигали).
  gfx.text рисует шрифтом 8x16 (CP866), поэтому можно писать по-русски.

  Правила: ракеткой отбиваем мяч и разбиваем все кирпичи.
  Мяч упал вниз — минус жизнь. Жизни кончились — GAME OVER.
  Кирпичи кончились — победа.

  Внутри логика разделена на «чистые» функции:
      Game.new_world()               — создать новую игру
      Game.step(world, dt, keys)     — пересчитать игру
      Game.render(world, gfx)        — нарисовать игру
  Их удобно тестировать без окна и без C-ядра.
]]

local Game = {}

------------------------------------------------------------------------
-- Константы
------------------------------------------------------------------------
Game.W, Game.H      = 640, 480
Game.PADDLE_W       = 90
Game.PADDLE_H       = 12
Game.PADDLE_Y       = 440
Game.PADDLE_SPEED   = 420
Game.BALL           = 10
Game.BALL_SPEED     = 320
Game.BALL_MAX       = 520
Game.SPEED_UP       = 1.02      -- после каждого кирпича мяч чуть быстрее
Game.COLS, Game.ROWS = 10, 6
Game.BRICK_W, Game.BRICK_H, Game.GAP = 56, 18, 4
Game.TOP            = 70
Game.LIVES          = 3
Game.BYE_TIME       = 1.5       -- сколько секунд показывать «До свидания!»

local W, H = Game.W, Game.H
local BALL = Game.BALL
local LEFT = (W - (Game.COLS * Game.BRICK_W + (Game.COLS - 1) * Game.GAP)) / 2

-- Цвета рядов сверху вниз
local ROW_COLORS = {
  { 255,  80,  80 }, { 255, 150,  60 }, { 255, 220,  70 },
  {  90, 220, 110 }, {  80, 170, 255 }, { 170, 110, 255 },
}

------------------------------------------------------------------------
-- Создание игры
------------------------------------------------------------------------
local function make_bricks()
  local bricks = {}
  for row = 1, Game.ROWS do
    for col = 1, Game.COLS do
      bricks[#bricks + 1] = {
        x = LEFT + (col - 1) * (Game.BRICK_W + Game.GAP),
        y = Game.TOP + (row - 1) * (Game.BRICK_H + Game.GAP),
        w = Game.BRICK_W,
        h = Game.BRICK_H,
        row = row,
        points = (Game.ROWS - row + 1) * 10,  -- верхний ряд 60 очков, нижний 10
      }
    end
  end
  return bricks
end

-- Положить мяч на ракетку
local function ball_on_paddle(world)
  world.ball.x  = world.paddle.x + Game.PADDLE_W / 2 - BALL / 2
  world.ball.y  = Game.PADDLE_Y - BALL
  world.ball.vx = 0
  world.ball.vy = 0
end

function Game.new_world()
  local world = {
    state  = "ready",         -- "ready" (мяч на ракетке) | "play" | "over" | "win" | "bye"
    paddle = { x = (W - Game.PADDLE_W) / 2 },
    ball   = { x = 0, y = 0, vx = 0, vy = 0 },
    bricks = make_bricks(),
    score  = 0,
    lives  = Game.LIVES,
  }
  ball_on_paddle(world)
  return world
end

-- Сколько очков стоят все кирпичи вместе (нужно для тестов)
function Game.total_points()
  local sum = 0
  for _, b in ipairs(make_bricks()) do sum = sum + b.points end
  return sum
end

------------------------------------------------------------------------
-- Вспомогательные функции
------------------------------------------------------------------------
local function clamp(v, lo, hi)
  return math.max(lo, math.min(hi, v))
end

local function speed_of(ball)
  return math.sqrt(ball.vx ^ 2 + ball.vy ^ 2)
end

-- Пересекаются ли мяч и прямоугольник
local function touches(ball, x, y, w, h)
  return ball.x < x + w and ball.x + BALL > x and ball.y < y + h and ball.y + BALL > y
end

-- Запуск мяча с ракетки: вверх под случайным углом до 30°
local function launch(world)
  local angle = (math.random() * 2 - 1) * math.rad(30)
  world.ball.vx = Game.BALL_SPEED * math.sin(angle)
  world.ball.vy = -Game.BALL_SPEED * math.cos(angle)
  world.state = "play"
end

------------------------------------------------------------------------
-- Столкновения
------------------------------------------------------------------------
local function hit_walls(ball)
  if ball.x < 0 then
    ball.x, ball.vx = 0, math.abs(ball.vx)
  elseif ball.x > W - BALL then
    ball.x, ball.vx = W - BALL, -math.abs(ball.vx)
  end
  if ball.y < 0 then
    ball.y, ball.vy = 0, math.abs(ball.vy)
  end
end

-- Отскок от ракетки: угол зависит от того, куда попал мяч (край — до 60°)
local function hit_paddle(world)
  local ball, p = world.ball, world.paddle
  if ball.vy > 0 and touches(ball, p.x, Game.PADDLE_Y, Game.PADDLE_W, Game.PADDLE_H) then
    local offset = ((ball.x + BALL / 2) - (p.x + Game.PADDLE_W / 2)) / (Game.PADDLE_W / 2)
    local angle = clamp(offset, -1, 1) * math.rad(60)
    local speed = speed_of(ball)
    ball.y  = Game.PADDLE_Y - BALL
    ball.vx = speed * math.sin(angle)
    ball.vy = -speed * math.cos(angle)
  end
end

-- Удар по кирпичу: кирпич исчезает, мяч отражается, начисляются очки
local function hit_brick(world)
  local ball = world.ball
  for i, b in ipairs(world.bricks) do
    if touches(ball, b.x, b.y, b.w, b.h) then
      -- насколько мяч «залез» в кирпич по горизонтали и по вертикали
      local over_x = math.min(b.x + b.w - ball.x, ball.x + BALL - b.x)
      local over_y = math.min(b.y + b.h - ball.y, ball.y + BALL - b.y)
      if over_x < over_y then
        ball.vx = -ball.vx                                  -- удар сбоку
        ball.x = (ball.x + BALL / 2 < b.x + b.w / 2) and (b.x - BALL) or (b.x + b.w)
      else
        ball.vy = -ball.vy                                  -- удар сверху/снизу
        ball.y = (ball.y + BALL / 2 < b.y + b.h / 2) and (b.y - BALL) or (b.y + b.h)
      end
      table.remove(world.bricks, i)
      world.score = world.score + b.points

      -- немного ускоряем мяч
      local k = math.min(speed_of(ball) * Game.SPEED_UP, Game.BALL_MAX) / speed_of(ball)
      ball.vx, ball.vy = ball.vx * k, ball.vy * k
      return
    end
  end
end

------------------------------------------------------------------------
-- Главный шаг логики
------------------------------------------------------------------------
-- Возвращает true, когда игру пора закрыть (после «До свидания!»).
function Game.step(world, dt, keys)
  keys = keys or {}
  dt = clamp(dt or 0, 0, 0.05)

  -- прощание: 1,5 секунды показываем надпись, потом просим ядро выйти
  if world.state == "bye" then
    world.bye_timer = world.bye_timer - dt
    return world.bye_timer <= 0
  end
  if keys.quit then
    world.state = "bye"
    world.bye_timer = Game.BYE_TIME
    return false
  end

  -- конец игры: по пробелу начинаем заново
  if world.state == "over" or world.state == "win" then
    if keys.fire then
      local fresh = Game.new_world()
      for k, v in pairs(fresh) do world[k] = v end
    end
    return false
  end

  -- ракетка: за мышью/пальцем (не быстрее обычной скорости) или клавишами
  local px
  if keys.pointer_x then
    local diff = keys.pointer_x - (world.paddle.x + Game.PADDLE_W / 2)
    local limit = Game.PADDLE_SPEED * dt
    px = world.paddle.x + clamp(diff, -limit, limit)
  else
    local dir = (keys.right and 1 or 0) - (keys.left and 1 or 0)
    px = world.paddle.x + dir * Game.PADDLE_SPEED * dt
  end
  world.paddle.x = clamp(px, 0, W - Game.PADDLE_W)

  -- мяч лежит на ракетке и ждёт пробела
  if world.state == "ready" then
    ball_on_paddle(world)
    if keys.fire then launch(world) end
    return false
  end

  -- мяч летит: двигаем маленькими шагами, чтобы не проскочить кирпич
  local ball = world.ball
  local steps = math.max(1, math.ceil(speed_of(ball) * dt / 4))
  local h = dt / steps
  for _ = 1, steps do
    ball.x = ball.x + ball.vx * h
    ball.y = ball.y + ball.vy * h
    hit_walls(ball)
    hit_paddle(world)
    hit_brick(world)

    if #world.bricks == 0 then
      world.state = "win"
      return false
    end

    if ball.y > H then                 -- мяч упал
      world.lives = world.lives - 1
      ball_on_paddle(world)
      world.state = (world.lives > 0) and "ready" or "over"
      return false
    end
  end
  return false
end

------------------------------------------------------------------------
-- Рисование
------------------------------------------------------------------------
-- Шрифт 8x16: ширина буквы 8*size. utf8.len считает буквы, а не байты.
local function centered(gfx, str, y, size, r, g, b)
  local width = utf8.len(str) * 8 * size
  gfx.text(str, (W - width) / 2, y, size, r, g, b)
end

function Game.render(world, gfx)
  gfx.clear(8, 10, 24)

  if world.state == "bye" then
    centered(gfx, "До свидания!", 200, 4, 255, 220, 90)
    return
  end

  -- верхняя панель
  gfx.text("ОЧКИ " .. world.score, 20, 14, 2, 230, 230, 230)
  local lives = "ЖИЗНИ " .. world.lives
  gfx.text(lives, W - 20 - utf8.len(lives) * 16, 14, 2, 230, 230, 230)
  gfx.rect(0, 52, W, 2, 40, 44, 80)

  -- кирпичи
  for _, b in ipairs(world.bricks) do
    local c = ROW_COLORS[b.row]
    gfx.rect(b.x, b.y, b.w, b.h, c[1], c[2], c[3])
  end

  -- ракетка и мяч
  gfx.rect(world.paddle.x, Game.PADDLE_Y, Game.PADDLE_W, Game.PADDLE_H, 200, 210, 230)
  gfx.rect(world.ball.x, world.ball.y, BALL, BALL, 255, 255, 255)

  -- надписи
  if world.state == "ready" then
    if world.score == 0 and world.lives == Game.LIVES then
      centered(gfx, "АРКАНОИД", 222, 5, 255, 255, 255)
      centered(gfx, "A/D, стрелки или мышь - ракетка", 310, 2, 170, 170, 200)
    end
    centered(gfx, "Нажмите ПРОБЕЛ", 350, 3, 255, 220, 90)
  elseif world.state == "over" then
    centered(gfx, "ИГРА ОКОНЧЕНА", 240, 4, 255, 90, 90)
    centered(gfx, "Нажмите ПРОБЕЛ", 340, 3, 255, 220, 90)
  elseif world.state == "win" then
    centered(gfx, "ПОБЕДА!", 240, 5, 90, 255, 140)
    centered(gfx, "Нажмите ПРОБЕЛ", 340, 3, 255, 220, 90)
  end
end

------------------------------------------------------------------------
-- Функции, которые вызывает ядро на C
------------------------------------------------------------------------
local world

function Game.load()
  world = Game.new_world()
end

function Game.update(dt, keys)
  return Game.step(world, dt, keys)   -- true = пора выходить
end

function Game.draw(gfx)
  Game.render(world, gfx)
end

return Game
