-- %APPDATA%\Rime\lua\legal_id.lua
-- 用法：输入 I + 17位或18位身份证号（不区分大小写，如 I33010619990501123X）

local weights = { 7, 9, 10, 5, 8, 4, 2, 1, 6, 3, 7, 9, 10, 5, 8, 4, 2 }
local check_map = { "1", "0", "X", "9", "8", "7", "6", "5", "4", "3", "2" }

-- 内置前 2 位省级行政区划代码
local provinces = {
    ["11"] = "北京", ["12"] = "天津", ["13"] = "河北", ["14"] = "山西", ["15"] = "内蒙古",
    ["21"] = "辽宁", ["22"] = "吉林", ["23"] = "黑龙江",
    ["31"] = "上海", ["32"] = "江苏", ["33"] = "浙江", ["34"] = "安徽", ["35"] = "福建", ["36"] = "江西", ["37"] = "山东",
    ["41"] = "河南", ["42"] = "湖北", ["43"] = "湖南", ["44"] = "广东", ["45"] = "广西", ["46"] = "海南",
    ["50"] = "重庆", ["51"] = "四川", ["52"] = "贵州", ["53"] = "云南", ["54"] = "西藏",
    ["61"] = "陕西", ["62"] = "甘肃", ["63"] = "青海", ["64"] = "宁夏", ["65"] = "新疆",
    ["71"] = "台湾", ["81"] = "香港", ["82"] = "澳门", ["83"] = "台湾"
}

-- 可选加载完整 6 位区划表（lua/id_area.lua），不存在也不报错
local ok_area, area_map = pcall(require, "id_area")
if not ok_area or type(area_map) ~= "table" then
    area_map = {}
end

-- 解析单条记录（兼容字符串和历史沿革数组）
local function resolve_area(entry, ym)
    if type(entry) == "string" then
        return entry
    end
    if type(entry) == "table" then
        -- 有出生年月时按时间段匹配；没有时取最后一条（最新/最近）
        local matched = nil
        if ym and #ym == 6 then
            for _, rec in ipairs(entry) do
                if (not rec.from or ym >= rec.from) and (not rec.to or ym <= rec.to) then
                    matched = rec
                    break
                end
            end
        end
        matched = matched or entry[#entry]
        if not matched then return nil end

        if matched.now and matched.now ~= "" and matched.now ~= matched.n then
            return string.format("%s(现:%s)", matched.n, matched.now)
        end
        return matched.n
    end
    return nil
end

local function get_area(code, ym)
    local prov = resolve_area(area_map[code:sub(1, 2)], ym) or provinces[code:sub(1, 2)]
    local city = (#code >= 4) and resolve_area(area_map[code:sub(1, 4) .. "00"], ym) or nil
    local dist = (#code >= 6) and resolve_area(area_map[code:sub(1, 6)], ym) or nil

    -- 2~3位：显示省
    if #code < 4 then
        return prov or "未知地区"
    end

    -- 4~5位：仅显示市一级（查不到市名时回退到省）
    if #code < 6 then
        if city and city ~= "" then
            return city
        end
        return prov or "未知地区"
    end

    -- 6位及以上：显示省市区
    local parts = {}
    if prov and prov ~= "" then
        table.insert(parts, prov)
    end
    if city and city ~= "" and (not prov or not city:find(prov, 1, true)) then
        table.insert(parts, city)
    end
    if dist and dist ~= "" then
        local last = parts[#parts]
        if last and dist:find(last, 1, true) then
            parts = { dist }
        else
            table.insert(parts, dist)
        end
    end

    if #parts == 0 then return "未知地区" end
    return table.concat(parts, "")
end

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
        local ym = len >= 12 and code:sub(7, 12) or nil
        local tip = len >= 2
            and string.format("%d/18 %s", len, get_area(code, ym))
            or  string.format("%d/18 身份证", len)
        yield(Candidate("legal_id", seg.start, seg._end, code, tip))
        return
    end

    if len > 18 then
        yield(Candidate("legal_id", seg.start, seg._end, code, string.format("✗ 超过18位(%d位)", len)))
        return
    end

    local first17 = code:sub(1, 17)
    if not first17:match("^%d+$") then
        yield(Candidate("legal_id", seg.start, seg._end, code, "✗ 前17位必须全为数字"))
        return
    end

    local area = get_area(code:sub(1, 6), code:sub(7, 12))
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
            and string.format("补全:%s｜%s %04d-%02d-%02d %s", expected, area, y, m, d, gender)
            or  string.format("补全:%s｜%s ✗ 出生日期非法", expected, area)
        yield(Candidate("legal_id", seg.start, seg._end, full, comment))
        return
    end

    -- 18位：完整校验
    if not date_ok then
        yield(Candidate("legal_id", seg.start, seg._end, code, string.format("✗ 日期非法｜%s %04d-%02d-%02d", area, y, m, d)))
        return
    end

    if code:sub(18, 18) == expected then
        local info = string.format("✓ %s｜%04d-%02d-%02d %s", area, y, m, d, gender)
        yield(Candidate("legal_id", seg.start, seg._end, code, info))
    else
        local fixed = first17 .. expected
        yield(Candidate("legal_id", seg.start, seg._end, code, "✗ 校验位错误"))
        yield(Candidate("legal_id", seg.start, seg._end, fixed, string.format("已修正｜%s｜%04d-%02d-%02d %s", area, y, m, d, gender)))
    end
end

return translator