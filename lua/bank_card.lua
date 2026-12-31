-- Rime 银行卡号校验与格式化 translator
-- 用法：输入大写 B + 银行卡号（例如 B6222021001123456789）
-- 选词：使用 ← / → 切换候选，空格或回车上屏

-- Luhn 校验：返回 (是否通过, 期望的最后一位校验码)
local function luhn_check(num)
    local len = #num
    local sum = 0
    -- 从倒数第二位开始向左遍历，偶数位（从右数第 2、4、6... 位）乘 2
    local double = true
    for i = len - 1, 1, -1 do
        local d = tonumber(num:sub(i, i))
        if double then
            d = d * 2
            if d > 9 then d = d - 9 end
        end
        sum = sum + d
        double = not double
    end
    local expected = (10 - (sum % 10)) % 10
    local actual = tonumber(num:sub(len, len))
    return actual == expected, tostring(expected)
end

-- 根据卡号前缀识别基础卡组织
local function detect_network(num)
    local p2 = tonumber(num:sub(1, 2)) or 0
    local p4 = tonumber(num:sub(1, 4)) or 0
    if num:sub(1, 2) == "62" then
        return "银联"
    elseif num:sub(1, 1) == "4" then
        return "Visa"
    elseif (p2 >= 51 and p2 <= 55) or (p4 >= 2221 and p4 <= 2720) then
        return "Mastercard"
    elseif num:sub(1, 2) == "34" or num:sub(1, 2) == "37" then
        return "Amex"
    elseif num:sub(1, 4) == "3528" or (p4 >= 3528 and p4 <= 3589) then
        return "JCB"
    end
    return "银行卡"
end

-- 按 4 位一组格式化卡号
local function format_groups(num)
    return (num:gsub("(%d%d%d%d)", "%1 "):gsub("%s+$", ""))
end

local function translator(input, seg)
    if not input:match("^B%d*$") then
        return
    end

    local num = input:sub(2)
    local len = #num

    if len == 0 then
        yield(Candidate("bank_card", seg.start, seg._end, "", "请输入银行卡号（12～19 位）"))
        return
    end

    local network = detect_network(num)

    -- 未满 12 位时仅提示当前位数与识别到的卡组织
    if len < 12 then
        yield(Candidate("bank_card", seg.start, seg._end, format_groups(num),
            string.format("%s｜已输入 %d 位", network, len)))
        return
    end

    if len > 19 then
        yield(Candidate("bank_card", seg.start, seg._end, "",
            string.format("✗ 超出常见卡号长度（当前 %d 位）", len)))
        return
    end

    local ok, expected = luhn_check(num)
    local status = ok and "✓ 校验通过" or ("✗ 校验位应为 " .. expected)
    local comment = string.format("%s｜%s｜%d 位", status, network, len)

    -- 候选 1：纯数字卡号
    yield(Candidate("bank_card", seg.start, seg._end, num, comment))
    -- 候选 2：每 4 位加空格的易读格式
    yield(Candidate("bank_card", seg.start, seg._end, format_groups(num), "格式化"))
end

return translator