-- %APPDATA%\Rime\lua\legal_id.lua
-- 用法：输入 I + 17位或18位身份证号（不区分大小写，如 I33010619990501123X）

local weights = { 7, 9, 10, 5, 8, 4, 2, 1, 6, 3, 7, 9, 10, 5, 8, 4, 2 }
local check_map = { "1", "0", "X", "9", "8", "7", "6", "5", "4", "3", "2" }

local function is_valid_date(y, m, d)
    if y < 1900 or y > 2100 or m < 1 or m > 12 or d < 1 then
        return false
    end
    local days_in_month = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }
    local is_leap = (y % 4 == 0 and y % 100 ~= 0) or (y % 400 == 0)
    if is_leap then days_in_month[2] = 29 end
    return d <= days_in_month[m]
end

local function calc_check_digit(first17)
    local sum = 0
    for i = 1, 17 do
        local digit = tonumber(first17:sub(i, i))
        if not digit then return nil end
        sum = sum + digit * weights[i]
    end
    return check_map[(sum % 11) + 1]
end

local function translator(input, seg)
    local raw = input:match("^[Ii]([%dXx]+)$")
    if not raw then return end

    local code = raw:upper()
    local len = #code

    if len < 17 then
        yield(Candidate("legal_id", seg.start, seg._end, code, "身份证校验：已输入 " .. len .. "/18 位"))
        return
    end

    local first17 = code:sub(1, 17)
    if not first17:match("^%d+$") then
        yield(Candidate("legal_id", seg.start, seg._end, code, "✗ 前17位必须全为数字"))
        return
    end

    local y = tonumber(code:sub(7, 10))
    local m = tonumber(code:sub(11, 12))
    local d = tonumber(code:sub(13, 14))
    local date_ok = is_valid_date(y, m, d)
    local gender = (tonumber(code:sub(17, 17)) % 2 == 1) and "男" or "女"
    local expected = calc_check_digit(first17)

    -- 17位：自动推算并补全第18位
    if len == 17 then
        local full = first17 .. expected
        local comment = date_ok
            and string.format("推算校验位: %s｜%04d-%02d-%02d %s", expected, y, m, d, gender)
            or  string.format("推算校验位: %s｜✗ 出生日期非法", expected)
        yield(Candidate("legal_id", seg.start, seg._end, full, comment))
        return
    end

    -- 18位：完整校验
    if len == 18 then
        if not date_ok then
            yield(Candidate("legal_id", seg.start, seg._end, code, "✗ 出生日期非法：" .. string.format("%04d-%02d-%02d", y, m, d)))
            return
        end
        if code:sub(18, 18) == expected then
            local info = string.format("✓ 有效｜%04d-%02d-%02d %s", y, m, d, gender)
            yield(Candidate("legal_id", seg.start, seg._end, code, info))
        else
            local fixed = first17 .. expected
            yield(Candidate("legal_id", seg.start, seg._end, code, "✗ 校验位错误（应为 " .. expected .. "）"))
            yield(Candidate("legal_id", seg.start, seg._end, fixed, "修正为正确校验位"))
        end
    end
end

return translator