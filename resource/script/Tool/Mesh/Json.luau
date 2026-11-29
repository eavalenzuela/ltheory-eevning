--!strict
-- JSON, read: enough of it for the files other programs write (a glTF's
-- account of itself); and written (Json.Encode), for the files this one
-- writes for them (Tool/Mesh/Glb's Write). An object is a table by key, an array a table by
-- place, and null is nil, so a null in an array ends it, as Luau has it.
-- What is not JSON is an error that says where.

local Json = {}

local ESCAPES: { [string]: string } = {
  n = "\n", t = "\t", r = "\r", b = "\b", f = "\f", ["/"] = "/", ["\\"] = "\\", ['"'] = '"',
}

function Json.Decode(text: string): any
  local at = 1
  local length = #text

  local function fail(what: string): never
    error(`Json: {what} at byte {at}`, 0)
  end

  local function skip()
    while at <= length do
      local c = string.byte(text, at)
      if c == 32 or c == 9 or c == 10 or c == 13 then
        at += 1
      else
        break
      end
    end
  end

  -- (at the quote it opens with)
  local function str(): string
    at += 1
    local parts: { string } = {}
    local from = at
    while true do
      if at > length then
        fail("a string that does not end")
      end
      local c = string.byte(text, at)
      if c == 34 then
        table.insert(parts, string.sub(text, from, at - 1))
        at += 1
        return table.concat(parts)
      elseif c == 92 then
        table.insert(parts, string.sub(text, from, at - 1))
        local escape = string.sub(text, at + 1, at + 1)
        if escape == "u" then
          local code = tonumber(string.sub(text, at + 2, at + 5), 16)
          if code == nil then
            fail("a \\u that is not four hex digits")
          end
          table.insert(parts, utf8.char(code :: number))
          at += 6
        else
          local plain = ESCAPES[escape]
          if plain == nil then
            fail("an escape that is not one")
          end
          table.insert(parts, plain)
          at += 2
        end
        from = at
      else
        at += 1
      end
    end
  end

  local value: () -> any

  local function array(): { any }
    at += 1
    local out: { any } = {}
    skip()
    if string.byte(text, at) == 93 then
      at += 1
      return out
    end
    while true do
      out[#out + 1] = value()
      skip()
      local c = string.byte(text, at)
      at += 1
      if c == 93 then
        return out
      elseif c ~= 44 then
        at -= 1
        fail("an array with no comma or end")
      end
    end
  end

  local function object(): { [string]: any }
    at += 1
    local out: { [string]: any } = {}
    skip()
    if string.byte(text, at) == 125 then
      at += 1
      return out
    end
    while true do
      skip()
      if string.byte(text, at) ~= 34 then
        fail("a key that is not a string")
      end
      local key = str()
      skip()
      if string.byte(text, at) ~= 58 then
        fail("a key with no colon after it")
      end
      at += 1
      out[key] = value()
      skip()
      local c = string.byte(text, at)
      at += 1
      if c == 125 then
        return out
      elseif c ~= 44 then
        at -= 1
        fail("an object with no comma or end")
      end
    end
  end

  value = function(): any
    skip()
    local c = string.byte(text, at)
    if c == nil then
      fail("nothing where a value should be")
    elseif c == 123 then
      return object()
    elseif c == 91 then
      return array()
    elseif c == 34 then
      return str()
    elseif string.sub(text, at, at + 3) == "true" then
      at += 4
      return true
    elseif string.sub(text, at, at + 4) == "false" then
      at += 5
      return false
    elseif string.sub(text, at, at + 3) == "null" then
      at += 4
      return nil
    end
    local number = string.match(text, "^-?%d+%.?%d*[eE]?[+-]?%d*", at)
    local parsed = if number then tonumber(number) else nil
    if number == nil or parsed == nil then
      fail("what is not a value")
    end
    at += #(number :: string)
    return parsed
  end

  local out = value()
  skip()
  if at <= length then
    fail("more after the end")
  end
  return out
end

-- A value as JSON. A table with anything at [1] (or marked by Json.ARRAY)
-- is an array; any other table an object, its keys in order (so the same
-- value is always the same text). Numbers whole are written whole.
Json.ARRAY = setmetatable({} :: { [any]: boolean }, { __mode = "k" })

-- An empty array (an empty table is otherwise an object).
function Json.Array(items: { any }?): { any }
  local out = items or {}
  Json.ARRAY[out] = true
  return out
end

local function quoted(s: string): string
  return '"' .. string.gsub(s, '[%c"\\]', function(c: string): string
    if c == '"' then
      return '\\"'
    elseif c == "\\" then
      return "\\\\"
    elseif c == "\n" then
      return "\\n"
    end
    return string.format("\\u%04x", string.byte(c))
  end) .. '"'
end

-- ('pretty': laid out a key or an item to a line, indented, for a person
-- to read and a diff to show; an array of numbers or strings on one line.)
function Json.Encode(value: any, pretty: boolean?): string
  local parts: { string } = {}
  local depth = 0
  local function newline()
    if pretty then
      table.insert(parts, "\n" .. string.rep("  ", depth))
    end
  end
  local function put(v: any)
    local kind = type(v)
    if v == nil then
      table.insert(parts, "null")
    elseif kind == "boolean" then
      table.insert(parts, if v then "true" else "false")
    elseif kind == "number" then
      if v ~= v or v == math.huge or v == -math.huge then
        error("Json: a number that JSON cannot hold", 0)
      elseif v == math.floor(v) and math.abs(v) < 2 ^ 53 then
        table.insert(parts, string.format("%d", v))
      else
        table.insert(parts, string.format("%.9g", v))
      end
    elseif kind == "string" then
      table.insert(parts, quoted(v))
    elseif kind == "table" then
      if v[1] ~= nil or Json.ARRAY[v] then
        -- (on one line, where nothing in it is a table)
        local flat = true
        for _, item in ipairs(v) do
          if type(item) == "table" then
            flat = false
          end
        end
        table.insert(parts, "[")
        depth += 1
        for index, item in ipairs(v) do
          if index > 1 then
            table.insert(parts, if pretty and flat then ", " else ",")
          end
          if not flat then
            newline()
          end
          put(item)
        end
        depth -= 1
        if not flat and #v > 0 then
          newline()
        end
        table.insert(parts, "]")
      else
        local keys: { string } = {}
        for key in v do
          table.insert(keys, tostring(key))
        end
        table.sort(keys)
        table.insert(parts, "{")
        depth += 1
        for index, key in keys do
          if index > 1 then
            table.insert(parts, ",")
          end
          newline()
          table.insert(parts, quoted(key))
          table.insert(parts, if pretty then ": " else ":")
          put(v[key])
        end
        depth -= 1
        if #keys > 0 then
          newline()
        end
        table.insert(parts, "}")
      end
    else
      error(`Json: a {kind} cannot be written`, 0)
    end
  end
  put(value)
  return table.concat(parts)
end

return Json
