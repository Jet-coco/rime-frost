-- Rime 期间与期限推算 translator
-- 用法（大写 D 开头）：
--   D+15          从今天起 +15 天（如上诉期）
--   D-30          从今天起 -30 天
--   D+2w / D+3m   从今天起 +2 周 / +3 个月（支持 d/w/m/y，默认 d）
--   D20261231+15  从 2026-12-31 起 +15 天
--   D20261231     查看指定日期的星期几及距今天数

local weekdays = { "日", "一", "二", "三", "四", "五", "六" }
local cn_digits = { ["0"] = "〇", ["1"] = "一", ["2"] = "二", ["3"] = "三", ["4"] = "四",
                    ["5"] = "五", ["6"] = "六", ["7"] = "七", ["8"] = "八", ["9"] = "九" }

local function days_in_month(y, m)
    local days = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }
    local is_leap = (y % 4 == 0 and y % 100 ~= 0) or (y % 400 == 0)
    if is_leap then days[2] = 29 end
    return days[m]
end

local function is_valid_date(y, m, d)
    if y < 1900 or y > 2100 or m < 1 or m > 12 or d < 1 then
        return false
    end
    return d <= days_in_month(y, m)
end

-- 将数字转为中文小写数字（用于汉字日期）
local function to_cn_year(y)
    return (tostring(y):gsub("%d", cn_digits))
end

local function to_cn_num(n)
    if n < 10 then return cn_digits[tostring(n)] end
    if n == 10 then return "十" end
    if n < 20 then return "十" .. cn_digits[tostring(n % 10)] end
    local tens = math.floor(n / 10)
    local ones = n % 10
    if ones == 0 then return cn_digits[tostring(tens)] .. "十" end
    return cn_digits[tostring(tens)] .. "十" .. cn_digits[tostring(ones)]
end

local function format_cn_date(t)
    return string.format("%s年%s月%s日", to_cn_year(t.year), to_cn_num(t.month), to_cn_num(t.day))
end

-- 按天/周/月/年加减日期（hour=12 避免夏令时边界误差）
local function add_offset(base_y, base_m, base_d, sign, amount, unit)
    local n = sign * amount
    if unit == "y" then
        local y = base_y + n
        local max_d = days_in_month(y, base_m)
        local d = base_d > max_d and max_d or base_d
        return os.date("*t", os.time({ year = y, month = base_m, day = d, hour = 12 }))
    elseif unit == "m" then
        local total_m = (base_y * 12 + (base_m - 1)) + n
        local y = math.floor(total_m / 12)
        local m = (total_m % 12) + 1
        local max_d = days_in_month(y, m)
        local d = base_d > max_d and max_d or base_d
        return os.date("*t", os.time({ year = y, month = m, day = d, hour = 12 }))
    elseif unit == "w" then
        local base_ts = os.time({ year = base_y, month = base_m, day = base_d, hour = 12 })
        return os.date("*t", base_ts + n * 7 * 86400)
    else
        local base_ts = os.time({ year = base_y, month = base_m, day = base_d, hour = 12 })
        return os.date("*t", base_ts + n * 86400)
    end
end

local function yield_date_candidates(seg, target, label)
    local wk = weekdays[target.wday]
    local weekend_tip = ""
    if target.wday == 7 then -- 周六 -> 顺延 2 天到周一
        local mon = os.date("*t", os.time({ year = target.year, month = target.month, day = target.day, hour = 12 }) + 2 * 86400)
        weekend_tip = string.format("｜逢周六，顺延参考 %d-%02d-%02d", mon.year, mon.month, mon.day)
    elseif target.wday == 1 then -- 周日 -> 顺延 1 天到周一
        local mon = os.date("*t", os.time({ year = target.year, month = target.month, day = target.day, hour = 12 }) + 86400)
        weekend_tip = string.format("｜逢周日，顺延参考 %d-%02d-%02d", mon.year, mon.month, mon.day)
    end

    local comment = string.format("星期%s｜%s%s", wk, label, weekend_tip)

    -- 候选 1：中文标准日期
    yield(Candidate("date_calc", seg.start, seg._end,
        string.format("%d年%d月%d日", target.year, target.month, target.day), comment))
    -- 候选 2：ISO 横线格式
    yield(Candidate("date_calc", seg.start, seg._end,
        string.format("%d-%02d-%02d", target.year, target.month, target.day), "星期" .. wk))
    -- 候选 3：文书汉字日期
    yield(Candidate("date_calc", seg.start, seg._end,
        format_cn_date(target), "大写日期"))
end

local function translator(input, seg)
    if not input:match("^D[0-9+%-dDwWmMyY]*$") then
        return
    end

    local body = input:sub(2)
    if body == "" then
        yield(Candidate("date_calc", seg.start, seg._end, "", "用法：D+15 / D+3m / D20261231+15"))
        return
    end

    local now = os.date("*t")
    local base_y, base_m, base_d = now.year, now.month, now.day
    local date_str, sign_str, num_str, unit_str

    -- 匹配 D20261231+15m
    date_str, sign_str, num_str, unit_str = body:match("^(%d%d%d%d%d%d%d%d)([+%-])(%d+)([dDwWmMyY]?)$")
    if date_str then
        base_y = tonumber(date_str:sub(1, 4))
        base_m = tonumber(date_str:sub(5, 6))
        base_d = tonumber(date_str:sub(7, 8))
        if not is_valid_date(base_y, base_m, base_d) then
            yield(Candidate("date_calc", seg.start, seg._end, "", "✗ 起始日期非法：" .. date_str))
            return
        end
    else
        -- 匹配 D+15m
        sign_str, num_str, unit_str = body:match("^([+%-])(%d+)([dDwWmMyY]?)$")
        if not sign_str then
            -- 匹配纯日期 D20261231
            local only_date = body:match("^(%d%d%d%d%d%d%d%d)$")
            if only_date then
                local y = tonumber(only_date:sub(1, 4))
                local m = tonumber(only_date:sub(5, 6))
                local d = tonumber(only_date:sub(7, 8))
                if not is_valid_date(y, m, d) then
                    yield(Candidate("date_calc", seg.start, seg._end, "", "✗ 日期非法：" .. only_date))
                    return
                end
                local target_ts = os.time({ year = y, month = m, day = d, hour = 12 })
                local today_ts = os.time({ year = now.year, month = now.month, day = now.day, hour = 12 })
                local diff = math.floor((target_ts - today_ts) / 86400 + 0.5)
                local label = diff == 0 and "今天" or (diff > 0 and (diff .. "天后") or ((-diff) .. "天前"))
                yield_date_candidates(seg, os.date("*t", target_ts), label)
            else
                yield(Candidate("date_calc", seg.start, seg._end, "", "输入中… 例：D+15 / D20261231+15"))
            end
            return
        end
    end

    local sign = (sign_str == "+") and 1 or -1
    local amount = tonumber(num_str)
    local unit = (unit_str == "" or not unit_str) and "d" or unit_str:lower()
    if amount > 36500 then
        yield(Candidate("date_calc", seg.start, seg._end, "", "✗ 跨度过大"))
        return
    end

    local target = add_offset(base_y, base_m, base_d, sign, amount, unit)
    local unit_name = ({ d = "天", w = "周", m = "个月", y = "年" })[unit]
    local label = string.format("%d-%02d-%02d %s%d%s", base_y, base_m, base_d, sign_str, amount, unit_name)
    yield_date_candidates(seg, target, label)
end

return translator