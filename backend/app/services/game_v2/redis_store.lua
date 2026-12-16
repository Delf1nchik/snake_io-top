local operation, prefix = ARGV[1], ARGV[2]
local ttl, lease_ttl = tonumber(ARGV[3]), tonumber(ARGV[4])
local lease, active = KEYS[1], KEYS[2]
local generation = redis.call('GET', lease)
local time = redis.call('TIME')
local now = tonumber(time[1]) * 1000 + math.floor(tonumber(time[2]) / 1000)

local function touch(id, room)
  redis.call('EXPIRE', room, ttl)
  redis.call('ZADD', active, now + ttl * 1000, id)
end

-- Маркер владельца сверяется в той же атомарной операции, что и запись.
if operation == 'release' or operation == 'rooms' or operation == 'publish' then
  if generation ~= ARGV[5] then return false end
  if operation == 'release' then return redis.call('DEL', lease) end

  if operation == 'rooms' then
    redis.call('EXPIRE', lease, lease_ttl)
    redis.call('ZREMRANGEBYSCORE', active, '-inf', now)
    local result = {}
    for _, id in ipairs(redis.call('ZRANGE', active, 0, -1)) do
      local room = prefix .. 'room:' .. id
      local fields = redis.call('HMGET', room, 'generation', 'angle', 'sequence', 'boost_until')
      if fields[1] == generation then
        result[#result + 1] = {id, fields[2], fields[3], (tonumber(fields[4]) or 0) > now and 1 or 0}
      else
        redis.call('ZREM', active, id)
      end
    end
    return result
  end

  local stream_prefix = ARGV[6] .. ':' .. prefix .. 'stream:'
  for i = 7, #ARGV, 5 do
    local id = ARGV[i]
    local room = prefix .. 'room:' .. id
    if redis.call('HGET', room, 'generation') == generation
      and redis.call('HEXISTS', room, 'left') == 0
      and redis.call('HEXISTS', room, 'finished') == 0 then
      redis.call('HSET', room, 'tick', ARGV[i + 1], 'snapshot', ARGV[i + 2])
      if ARGV[i + 3] == '1' then
        redis.call('HSET', room, 'finished', '1')
        redis.call('ZREM', active, id)
        redis.call('EXPIRE', room, ttl)
        local owner = redis.call('HGET', room, 'owner')
        local user_key = prefix .. 'user:' .. owner
        -- Итог ставится в очередь в той же операции, что и финальный снимок.
        if ARGV[i + 4] ~= '' then
          redis.call('HSET', prefix .. 'results', id, cjson.encode({owner, cjson.decode(ARGV[i + 4])}))
        end
        if redis.call('GET', user_key) == id then redis.call('DEL', user_key) end
      end
      -- Публикуем тот же бинарный снимок без второго запроса от Runner.
      redis.call('PUBLISH', stream_prefix .. id, ARGV[i + 1] .. ':' .. ARGV[i + 2])
    end
  end
  return true
end

local user, id = ARGV[5], ARGV[6]
local user_key = prefix .. 'user:' .. user
if operation == 'start' then
  if not generation then return {'unavailable'} end
  local current = redis.call('GET', user_key)
  if current then
    local current_room = prefix .. 'room:' .. current
    if redis.call('HGET', current_room, 'generation') == generation
      and redis.call('HGET', current_room, 'left') == false then
      touch(current, current_room)
      redis.call('EXPIRE', user_key, ttl)
      return {'existing', current}
    end
  end

  local room = prefix .. 'room:' .. id
  redis.call('HSET', room, 'owner', user, 'generation', generation, 'angle', '0', 'sequence', '-1')
  redis.call('SET', user_key, id, 'EX', ttl)
  touch(id, room)
  return {'created', id}
end

local room = prefix .. 'room:' .. id
if redis.call('HGET', room, 'owner') ~= user then return {'missing'} end
if redis.call('HGET', room, 'left') then
  if operation == 'leave' then return {'ok'} end
  return {'ended'}
end
local finished = redis.call('HEXISTS', room, 'finished') == 1
if not finished and redis.call('HGET', room, 'generation') ~= generation then return {'ended'} end

if operation == 'leave' then
  redis.call('HSET', room, 'left', '1')
  redis.call('HDEL', room, 'snapshot')
  redis.call('ZREM', active, id)
  redis.call('EXPIRE', room, ttl)
  if redis.call('GET', user_key) == id then redis.call('DEL', user_key) end
  return {'ok'}
end

if finished then
  if operation == 'state' then
    local tick = redis.call('HGET', room, 'tick')
    if tonumber(tick) > tonumber(ARGV[7]) then return {'ok', redis.call('HGET', room, 'snapshot')} end
    return {'empty'}
  end
  return {'ended'}
end

if operation == 'input' then
  if tonumber(ARGV[8]) <= tonumber(redis.call('HGET', room, 'sequence')) then return {'stale'} end
  redis.call('HSET', room, 'angle', ARGV[7], 'sequence', ARGV[8], 'boost_until', now + tonumber(ARGV[9]))
end
touch(id, room)
redis.call('EXPIRE', user_key, ttl)

if operation == 'state' then
  local tick = redis.call('HGET', room, 'tick')
  if not tick or tonumber(tick) <= tonumber(ARGV[7]) then return {'empty'} end
  return {'ok', redis.call('HGET', room, 'snapshot')}
end
return {'ok'}
