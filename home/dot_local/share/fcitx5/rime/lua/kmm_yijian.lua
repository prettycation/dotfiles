-- 空明码一简表（方案 B），按 chord_composer/alphabet 排列物理键。
-- https://github.com/JackTheMico/rime-kmm/blob/main/docs/kongmingma-yijian-table.md
-- 每组依次为单手、单手加空格。左右手须在镜像合并前区分。
local slots = {
    ["a"] = {"地", "等"},  [";"] = {"；", "由"},
    ["av"] = {"性", "教"},  ["m;"] = {"定", "代"},
    ["b"] = {"部", "并"},  ["n"] = {"不", "被"},
    ["qw"] = {"本", "表"},  ["op"] = {"把", "比"},
    ["c"] = {"成", "长"},  [","] = {"，", "此"},
    ["cf"] = {"出", "重"},  ["j,"] = {"从", "产"},
    ["d"] = {"大", "道"},  ["k"] = {"的", "都"},
    ["dv"] = {"对", "当"},  ["mk"] = {"得", "动"},
    ["e"] = {"而", "新"},  ["i"] = {"到", "最"},
    ["ev"] = {"二", "原"},  ["mi"] = {"儿", "信"},
    ["f"] = {"中", "己"},  ["j"] = {"发", "手"},
    ["sg"] = {"法", "东"},  ["hl"] = {"分", "化"},
    ["g"] = {"国", "关"},  ["h"] = {"个", "高"},
    ["dg"] = {"公", "果"},  ["hk"] = {"工", "合"},
    ["wf"] = {"好", "还"},  ["jo"] = {"和", "很"},
    ["ar"] = {"后", "或"},  ["u;"] = {"行", "话"},
    ["we"] = {"以", "制"},  ["io"] = {"有", "应"},
    ["eg"] = {"知", "声"},  ["hi"] = {"主", "给"},
    ["df"] = {"家", "军"},  ["jk"] = {"就", "机"},
    ["xf"] = {"经", "将"},  ["j."] = {"进", "间"},
    ["sd"] = {"看", "身"},  ["kl"] = {"可", "战"},
    ["dr"] = {"开", "提"},  ["uk"] = {"但", "世"},
    ["sf"] = {"里", "两"},  ["jl"] = {"了", "利"},
    ["sr"] = {"理", "老"},  ["ul"] = {"力", "立"},
    ["cv"] = {"么", "民"},  ["m,"] = {"们", "明"},
    ["wd"] = {"没", "美"},  ["ko"] = {"面", "门"},
    ["sc"] = {"能", "加"},  [",l"] = {"你", "向"},
    ["se"] = {"那", "及"},  ["il"] = {"内", "次"},
    ["wr"] = {"过", "西"},  ["uo"] = {"多", "政"},
    ["aw"] = {"三", "员"},  ["o;"] = {"者", "度"},
    ["qr"] = {"方", "斯"},  ["up"] = {"年", "相"},
    ["qf"] = {"点", "解"},  ["jp"] = {"十", "常"},
    ["q"] = {"要", "前"},  ["p"] = {"去", "只"},
    ["qv"] = {"起", "情"},  ["mp"] = {"其", "全"},
    ["r"] = {"来", "日"},  ["u"] = {"人", "任"},
    ["et"] = {"然", "水"},  ["yi"] = {"如", "先"},
    ["s"] = {"上", "生"},  ["l"] = {"是", "所"},
    ["sv"] = {"说", "事"},  ["ml"] = {"时", "实"},
    ["t"] = {"天", "它"},  ["y"] = {"他", "头"},
    ["qt"] = {"同", "体"},  ["yp"] = {"她", "特"},
    ["er"] = {"于", "月"},  ["ui"] = {"用", "见"},
    ["wg"] = {"正", "名"},  ["ho"] = {"第", "海"},
    ["v"] = {"会", "回"},  ["m"] = {"这", "什"},
    ["zs"] = {"业", "真"},  ["l/"] = {"使", "通"},
    ["w"] = {"为", "问"},  ["o"] = {"我", "物"},
    ["wv"] = {"无", "文"},  ["mo"] = {"外", "位"},
    ["x"] = {"下", "小"},  ["."] = {"。", "些"},
    ["xd"] = {"学", "心"},  ["k."] = {"现", "想"},
    ["ef"] = {"也", "意"},  ["ji"] = {"一", "与"},
    ["wt"] = {"样", "已"},  ["yo"] = {"因", "又"},
    ["z"] = {"在", "自"},  ["/"] = {"、", "之"},
    ["zf"] = {"子", "作"},  ["j/"] = {"着", "种"},
}
slots.sef, slots.jil = slots.qv, slots.mp

local M = {}
local start_key = KeyEvent("Control+Alt+Shift+F30")
local end_key = KeyEvent("Control+Alt+Shift+F31")
local punct = { A = ";", C = ",", X = ".", Z = "/" }

function M.init(env)
    env.original = Projection()
    env.original:load(env.engine.schema.config:get_list("kmm/original"))
end

local function finish(env, raw)
    local ctx = env.engine.context
    local keys = raw:gsub("[ACXZ]", punct)
    local pair = slots[keys:gsub(" $", "")]
    if pair and ctx:get_option("kmm_yijian") and not ctx:is_composing()
        and not ctx:get_option("ascii_mode") and not ctx:get_option("s2t")
        and not ctx:get_option("s2hk") and not ctx:get_option("s2tw") then
        env.engine:commit_text(pair[keys:sub(-1) == " " and 2 or 1])
        return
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
    -- 原生处理器同步发送一组按键。仅在两个边界之间收集，逐会话保存。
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
    if env.raw == nil then return 2 end
    if key:release() or key.modifier ~= 0 or #env.raw >= 4
        or key.keycode < 32 or key.keycode > 122 then
        env.raw = nil
        return 2
    end
    env.raw = env.raw .. string.char(key.keycode)
    return 1
end

return M
