-- Q11 小鹤一简。索引为 chord_composer/alphabet 顺序的物理按键。
-- 四列：裸键、左空格、右空格、双空格。空位回退原并击。
-- 右手符号组合也走原并击。单空格键盘优先用按键同侧的空格列。
-- 指法以万象并击的 xform 输出为准。N+O 和 N+I 保留 W 和 E，不占用一简。
local slots = {
    ["a"] = {"一", "按", "安", false},
    [";"] = {"啊", "哎", "爱", false},
    ["ar"] = {"阿", "案", false, false},
    ["u;"] = {"唉", false, "暗", false},
    ["b"] = {"不", "本", "并", "版"},
    ["n"] = {"部", "被", "把", "包"},
    ["qw"] = {"表", "吧", "帮", "办"},
    ["op"] = {"比", "变", "别", "半"},
    ["c"] = {"从", "次", "错", "擦"},
    [","] = {"此", "存", "才", "凑"},
    ["sdv"] = {"词", "菜", "猜", false},
    ["mkl"] = {"测", "曾", "层", false},
    ["d"] = {"的", "地", "对", "等"},
    ["k"] = {"大", "得", "到", "代"},
    ["dv"] = {"道", "动", "但", "点"},
    ["mk"] = {"都", "第", "定", "度"},
    ["xc"] = {"当", "东", "打", "单"},
    ["e"] = {"而", "儿", "额", false},
    ["i"] = {"二", "饿", "嗯", false},
    ["ev"] = {"呃", false, false, false},
    ["mi"] = {"诶", false, false, false},
    ["f"] = {"发", "法", "反", "飞"},
    ["j"] = {"方", "份", "分", "付"},
    ["sg"] = {"饭", "复", "风", "否"},
    ["hl"] = {"费", "房", "服", "防"},
    ["af"] = {"放", "非", "翻", "烦"},
    ["g"] = {"个", "过", "工", "够"},
    ["h"] = {"国", "关", "公", "感"},
    ["dg"] = {"高", "给", "刚", "干"},
    ["hk"] = {"果", "搞", "该", "光"},
    ["ag"] = {"更", "跟", "改", "管"},
    ["wf"] = {"和", "后", "还", "很"},
    ["jo"] = {"会", "好", "行", "换"},
    ["av"] = {"化", "回", "合", "号"},
    ["m;"] = {"话", "海", "或", "花"},
    ["we"] = {"出", "长", "产", "超"},
    ["io"] = {"成", "常", "重", "传"},
    ["wef"] = {"吃", "差", "处", "除"},
    ["jio"] = {"查", "场", "车", "程"},
    ["df"] = {"就", "经", "军", "将"},
    ["jk"] = {"家", "机", "进", "解"},
    ["xf"] = {"加", "见", "己", "建"},
    ["j."] = {"间", "及", "教", "记"},
    ["xv"] = {"几", "叫", "接", "件"},
    ["sd"] = {"可", "开", "卡", "款"},
    ["kl"] = {"看", "空", "快", "客"},
    ["dr"] = {"口", "靠", "块", "控"},
    ["uk"] = {"考", "课", "库", "困"},
    ["sf"] = {"了", "里", "力", "类"},
    ["jl"] = {"来", "两", "理", "量"},
    ["sr"] = {"利", "立", "路", "拉"},
    ["ul"] = {"老", "连", "啦", "离"},
    ["cv"] = {"们", "没", "民", "卖"},
    ["m,"] = {"么", "明", "面", "码"},
    ["wd"] = {"美", "门", "忙", "某"},
    ["ko"] = {"名", "慢", "嘛", "秒"},
    ["as"] = {"吗", "买", "每", "满"},
    ["sc"] = {"你", "那", "内", "女"},
    ["ml"] = {"能", "呢", "年", "南"},
    ["se"] = {"哪", "难", "您", "念"},
    ["il"] = {"拿", "男", "弄", "脑"},
    ["wr"] = {"月", "哦", false, false},
    ["uo"] = {"由", false, "噢", false},
    ["aw"] = {false, false, false, false},
    ["o;"] = {false, false, false, false},
    ["qr"] = {"跑", "拍", "配", "拼"},
    ["up"] = {"怕", "平", "排", "品"},
    ["qf"] = {"片", "票", "篇", "偏"},
    ["jp"] = {"盘", "屏", "牌", "派"},
    ["q"] = {"去", "其", "全", "清"},
    ["p"] = {"起", "情", "前", "强"},
    ["sef"] = {"请", "群", "取", "求"},
    ["jil"] = {"钱", "切", "区", "气"},
    ["r"] = {"人", "如", "任", "仍"},
    ["u"] = {"然", "让", "日", "若"},
    ["et"] = {"入", "热", "软", "弱"},
    ["yi"] = {"认", "容", "肉", false},
    ["s"] = {"所", "斯", "送", "思"},
    ["l"] = {"三", "四", "算", "虽"},
    ["sv"] = {"随", "岁", "速", "扫"},
    ["nl"] = {"搜", "死", "色", "锁"},
    ["t"] = {"他", "天", "它", "图"},
    ["y"] = {"同", "头", "她", "条"},
    ["qt"] = {"体", "特", "太", "题"},
    ["yp"] = {"通", "听", "提", "推"},
    ["er"] = {"是", "说", "生", "世"},
    ["ui"] = {"上", "事", "时", "什"},
    ["ser"] = {"实", "使", "手", "身"},
    ["uil"] = {"十", "声", "水", "谁"},
    ["v"] = {"这", "着", "种", "政"},
    ["m"] = {"中", "主", "之", "真"},
    ["zs"] = {"只", "知", "制", "找"},
    ["l/"] = {"者", "战", "正", "转"},
    ["w"] = {"我", "无", "问", "忘"},
    ["o"] = {"为", "物", "外", "微"},
    ["wv"] = {"位", "万", "往", "稳"},
    ["mo"] = {"文", "五", "晚", "味"},
    ["zx"] = {"完", "玩", "网", "未"},
    ["x"] = {"下", "学", "小", "向"},
    ["."] = {"多", "些", "现", "先"},
    ["xd"] = {"心", "新", "相", "西"},
    ["k."] = {"想", "性", "修", "信"},
    ["at"] = {"写", "像", "需", "笑"},
    ["zv"] = {"选", "线", "系", "项"},
    ["ef"] = {"有", "要", "于", "应"},
    ["ji"] = {"以", "用", "也", "已"},
    ["wt"] = {"样", "与", "业", "又"},
    ["yo"] = {"因", "原", "意", "员"},
    ["z"] = {"在", "自", "最", "组"},
    ["/"] = {"子", "再", "作", "坐"},
    ["zf"] = {"做", "字", "早", "左"},
    ["j/"] = {"走", "总", "怎", "咋"},
}

local M = {}
local start_key = KeyEvent("Control+Alt+Shift+F30")
local end_key = KeyEvent("Control+Alt+Shift+F31")
local punct = { A = ";", C = ",", X = ".", Z = "/" }

-- Q11-Spaces.ps1 只发布空格状态。没有设备时不等待、不重试。
local root = package.config:sub(1,1) == "\\" and rime_api.get_user_data_dir()
local path = root and root ~= "" and (root .. "/Rime-Q11-spaces.v1")
local function snapshot()
    if not path then return end
    local f, _, err = io.open(path, "rb")
    if not f then return nil, nil, nil, nil, "open failed " .. tostring(err) end
    local line = f:read(24)
    f:close()
    if not line or #line ~= 24 then return nil, nil, nil, nil, "short read" end
    local stamp, seq, now, peak = line:match("^Q1 (%d+) (%d+) ([012356])([0-3])\n$")
    if not stamp then return nil, nil, nil, nil, "invalid frame" end
    if math.abs(os.time() - tonumber(stamp)) > 1 then
        return nil, nil, nil, nil, "stale"
    end
    return tonumber(now) % 4, tonumber(peak), seq, tonumber(now) > 3
end

-- 每次加载仅报告一次连通性，不记录键位、输入内容或路径。
local checked, checked_chord = false, false
function M.init(env)
    if path and not checked then
        checked = true
        pcall(function()
            local _, _, _, _, err = snapshot()
            log.info("Q11 snapshot: " .. (err or "ready"))
        end)
    end
    env.detached = {}
    env.original = Projection()
    env.original:load(env.engine.schema.config:get_list("kmm/original"))
end

local function enabled(ctx)
    return ctx:get_option("kmm_yijian") and not ctx:get_option("ascii_mode")
        and not ctx:get_option("s2t") and not ctx:get_option("s2hk")
        and not ctx:get_option("s2tw")
end

-- 只用同一次按压的矩阵帧更新侧别。松键后的 00 不能抹掉已确认的侧别。
local function observe(press, now, peak, seq)
    if not seq or peak == 0 or (press.seq and press.seq ~= seq) then return end
    if now ~= 0 or seq ~= press.idle then
        press.seq, press.side = seq, peak
    end
end

local function replay(env, key)
    env.replaying = true
    env.engine:process_key(key)
    env.replaying = nil
end

-- 首松结算后，原生并击器仍记着按住的字母。在下一组开始前先让它们
-- 退出原生按键集合，否则旧字母的松键会提前结算新组（甚至只打出空格）。
local function detach(env)
    if not env.tail then return end
    for code in pairs(env.tail) do
        replay(env, KeyEvent(code, 1 << 30))
        env.detached[code] = true
    end
    env.tail, env.finished_space = nil, nil
end

local function space_event(key, env)
    if env.replaying then return 2 end
    local code, up = key.keycode, key:release()
    local active = enabled(env.engine.context)
    local press = env.press
    if not active or (not up and key.modifier ~= 0) or code < 32 or code > 122 then
        -- 回车、方向键或快捷键也会结束等待，先交还上一个空格。
        if active and press and press.deferred then
            press.up = true
            replay(env, press.deferred)
        end
        env.press, env.tail, env.finished_space = nil, nil, nil
        env.detached = {}
        return 2
    end
    if env.detached[code] then
        if up then env.detached[code] = nil end
        return 1
    end

    local now, peak, seq, fresh, repeated_tap
    if code == 32 or (press and press.deferred) then
        now, peak, seq, fresh = snapshot()
    end
    if press and press.deferred then
        observe(press, now, peak, seq)
        local release = press.deferred
        press.deferred = nil
        -- Q11 的第二个空格会先发 Space-up，再发同序号的 Space-down。
        -- 两个空格可以都先于字母按下。其他事件到来时先补回原来的松键。
        if code == 32 and not up and seq == press.seq and (now ~= 0 or peak == 3) then
            return 1
        end
        -- 两次独立点按连在一起时，不把第二个空格留到下一次输入。
        repeated_tap = code == 32 and not up and seq ~= press.seq
            and not env.engine.context:is_composing()
        press.up = true
        replay(env, release)
    end
    if code ~= 32 then
        if env.tail then
            if up then
                env.tail[code] = nil
                if not next(env.tail) then env.tail, env.finished_space = nil, nil end
            elseif not env.tail[code] then
                detach(env)
            end
        end
        return 2
    end
    if not up then
        -- 空闲帧可能还保留上一组的序号，新按键的矩阵帧会稍后抵达。
        if seq and seq == env.finished_space and now ~= 0 then return 1 end
        detach(env)
        env.finished_space = nil
        if press and not press.up and press.seq == seq then
            observe(press, now, peak, seq)
            if press.bounce then return 1 end
        else
            press = { idle = now == 0 and seq or nil, repeated_tap = repeated_tap }
            observe(press, now, peak, seq)
            env.press = press
        end
    elseif press and not press.up then
        observe(press, now, peak, seq)
        local tap = press.repeated_tap and not env.engine.context:is_composing()
        if not press.bounce and seq == press.seq and (now == 3 or (fresh and not tap)) then
            -- 真正的候选应立即确认。组键提示也会使 is_composing() 为真，
            -- 但它没有输入串。等原生处理完这次选词再过滤同序号的重复按下。
            if env.engine.context.input ~= "" then
                press.up = true
                replay(env, key)
                env.finished_space = seq
            else
                press.bounce = true
                if now ~= 3 then press.deferred = KeyEvent(32, key.modifier) end
            end
            return 1
        end
        press.up = true
    end
    return 2
end

local function finish(env, raw)
    local ctx = env.engine.context
    local keys = raw:gsub("[ACXZ]", punct)
    local row = slots[keys:gsub(" $", "")]
    if row and enabled(ctx) and not ctx:is_composing() then
        local side = 0
        if keys:sub(-1) == " " then
            local now, peak, seq, _, err = snapshot()
            local press = env.press
            if press then observe(press, now, peak, seq) end
            if path and not checked_chord then
                checked_chord = true
                pcall(function()
                    log.info("Q11 chord: " .. (err or (peak > 0 and "ready" or "idle")))
                end)
            end
            if press and press.side then
                side = press.side
            else
                side = keys:find("^[qwertasdfgzxcvb]") and 1 or 2
                if not row[side + 1] then side = 3 - side end
            end
            if press and press.up and row[side + 1] then
                env.finished_space = press.seq
                env.tail = {}
                for i = 1, #keys - 1 do env.tail[keys:byte(i)] = true end
            end
        elseif env.press and not env.press.up then
            -- 上一组已由首键松开结算，原生处理器不会重发仍按住的空格。
            local now = snapshot()
            if now and now > 0 then side = now end
        end
        if row[side + 1] then
            env.engine:commit_text(row[side + 1])
            return
        end
    end

    -- 在原生并击发送阶段回送原规则的结果。此时 chord_composer 不会再次组键。
    local code = env.original:apply(keys)
    for i = 1, #code do
        if not env.engine:process_key(KeyEvent(code:byte(i), 0)) then
            env.engine:commit_text(code:sub(i, i))
        end
    end
end

function M.func(key, env)
    if key:eq(start_key) then
        env.raw = ""
        return 1
    end
    if key:eq(end_key) and env.raw then
        local raw = env.raw
        env.raw = nil
        finish(env, raw)
        return 1
    end
    if env.raw == nil then return space_event(key, env) end
    if key:release() or key.modifier ~= 0 or #env.raw >= 4
        or key.keycode < 32 or key.keycode > 122 then
        env.raw = nil
        return 2
    end
    env.raw = env.raw .. string.char(key.keycode)
    return 1
end

return M
