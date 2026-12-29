#Requires AutoHotkey v2.0
#SingleInstance Ignore

; The switcher starts this helper only for LeopardWM. Exit with the daemon.
if !ProcessExist("leopardwm.exe")
    ExitApp
SetTimer(CheckDaemon, 1000)

CheckDaemon() {
    if !ProcessExist("leopardwm.exe")
        ExitApp
}

Lwm(args, throttle := false) {
    static last := 0
    if throttle && A_TickCount - last < 150
        return
    if throttle
        last := A_TickCount
    Run("lwm.exe " args, , "Hide")
}

; LeopardWM v0.4.7 IPC v4. The CLI's workspace summary omits the rows.
; Each request gets one newline-terminated reply on a fresh user-scoped pipe.
LwmRequest(command, index?, timeout := 750) {
    scope := EnvGet("LEOPARDWM_PIPE_SCOPE")
    if scope = ""
        scope := EnvGet("USERDOMAIN") "\" A_UserName
    scope := Trim(RegExReplace(SubStr(scope, 1, 64), "[^A-Za-z0-9_.-]", "_"), "_")
    name := "\\.\pipe\leopardwm" (scope != "" ? "_" scope : "")
    ; OPEN_EXISTING, SECURITY_SQOS_PRESENT | SECURITY_ANONYMOUS
    pipe := DllCall("CreateFileW", "Str", name, "UInt", 0xC0000000, "UInt", 0,
        "Ptr", 0, "UInt", 3, "UInt", 0x100000, "Ptr", 0, "Ptr")
    if pipe = -1
        throw OSError()
    try {
        arg := IsSet(index) ? ',"index":' Integer(index) : ""
        request := '{"type":"' command '"' arg '}`n'
        if !DllCall("WriteFile", "Ptr", pipe, "AStr", request, "UInt", StrLen(request),
            "UInt*", &written := 0, "Ptr", 0) || written != StrLen(request)
            throw OSError()
        reply := Buffer(65536), used := 0, start := A_TickCount
        while used < reply.Size && A_TickCount - start < timeout {
            if !DllCall("PeekNamedPipe", "Ptr", pipe, "Ptr", 0, "UInt", 0, "Ptr", 0,
                "UInt*", &available := 0, "Ptr", 0)
                throw OSError()
            if !available {
                Sleep(1)
                continue
            }
            if !DllCall("ReadFile", "Ptr", pipe, "Ptr", reply.Ptr + used,
                "UInt", Min(available, reply.Size - used), "UInt*", &count := 0, "Ptr", 0) || !count
                throw OSError()
            used += count
            if NumGet(reply, used - 1, "UChar") = 10
                return StrGet(reply, used, "UTF-8")
        }
        throw Error("No complete LeopardWM reply")
    } finally DllCall("CloseHandle", "Ptr", pipe)
}

; Only act when Windows and LeopardWM agree on the foreground window.
FocusedState(hwnd, timeout := 750) {
    state := LwmRequest("query_focused", , timeout)
    if !InStr(state, '"status":"focused_window"')
        || !RegExMatch(state, '"window_id":(\d+)', &id) || id[1] != hwnd
        || !WinActive(hwnd)
        return ""
    return state
}

IsWezTerm(hwnd) {
    ; The class also works across integrity levels. --class can override it.
    return WinGetClass(hwnd) = "org.wezfurlong.wezterm" || WinGetProcessName(hwnd) = "wezterm-gui.exe"
}

; #HotIf must decide before Windows delivers the original key. Leave WezTerm
; alone when the pipe is busy, focus is changing or the window is floating.
UseManagerKeys(tiledOnly := false) {
    try {
        if !ProcessExist("leopardwm.exe") || WinExist("ahk_class LeopardWMOverview ahk_exe leopardwm.exe")
            return false
        hwnd := WinExist("A")
        if !hwnd
            return false
        if !tiledOnly && !IsWezTerm(hwnd)
            return true
        return !!InStr(FocusedState(hwnd, 60), '"is_floating":false')
    } catch {
        return false
    }
}

ManagerAction(action) {
    try {
        hwnd := WinExist("A")
        ; Workspace navigation must work even on an empty desktop.
        terminal := IsWezTerm(hwnd)
        if action != "workspace_next" || terminal {
            state := FocusedState(hwnd)
            if !state || (terminal && !InStr(state, '"is_floating":false'))
                return
        }
        if hwnd && WinActive(hwnd)
            LwmRequest(action)
    } catch {
        ; The target or daemon disappeared. Never replay a close or move.
        return
    }
}

; Use physical outer bounds for both capture and SetWindowPos. LeopardWM's
; own rect is a DWM visible frame and excludes invisible resize borders.
FloatingFrame(hwnd, saved := 0, notify := false) {
    if !WinActive(hwnd) || WinGetMinMax(hwnd)
        return 0
    ; AHK hotkeys and timers share this OS thread. Do not let another
    ; callback inherit the temporary per-monitor DPI context.
    previous := A_IsCritical
    Critical
    try {
        context := DllCall("User32\SetThreadDpiAwarenessContext", "Ptr", -4, "Ptr")
        if !context
            return 0
        monitor := DllCall("User32\MonitorFromWindow", "Ptr", hwnd, "UInt", 0, "Ptr")
        dpi := DllCall("User32\GetDpiForWindow", "Ptr", hwnd, "UInt")
        info := Buffer(40)
        NumPut("UInt", info.Size, info)
        if !monitor || !dpi || !DllCall("User32\GetMonitorInfoW", "Ptr", monitor, "Ptr", info)
            return 0
        ; Include both corners of rcWork so reconnects and resolution changes
        ; cannot put the restored window outside the new work area.
        key := WinGetPID(hwnd) ":" monitor ":" dpi ":" NumGet(info, 20, "Int64") ":" NumGet(info, 28, "Int64")
        if !saved {
            WinGetPos(&x, &y, &w, &h, hwnd)
            return {key: key, x: x, y: y, w: w, h: h, pending: false}
        }
        if key != saved.key || !WinActive(hwnd) || GetKeyState("LButton", "P")
            return 0
        if notify {
            DllCall("User32\NotifyWinEvent", "UInt", 0x800B, "Ptr", hwnd, "Int", 0, "Int", 0)
            return 1
        }
        ; SWP_ASYNCWINDOWPOS | NOOWNERZORDER | NOACTIVATE | NOZORDER
        return DllCall("User32\SetWindowPos", "Ptr", hwnd, "Ptr", 0,
            "Int", saved.x, "Int", saved.y, "Int", saved.w, "Int", saved.h, "UInt", 0x4214)
    } finally {
        if IsSet(context) && context
            DllCall("User32\SetThreadDpiAwarenessContext", "Ptr", context, "Ptr")
        Critical previous
    }
}

RestoreFloating(frames, hwnd, saved, notify := false) {
    try {
        if frames.Get(hwnd, 0) != saved || !WinActive(hwnd)
            return
        state := FocusedState(hwnd)
        if frames.Get(hwnd, 0) != saved || !InStr(state, '"is_floating":true')
            return
        if FloatingFrame(hwnd, saved, notify) && !notify {
            saved.pending := false
            ; v0.4.7 suppresses move events for 250 ms after layout. Report
            ; the live position afterwards, never repeat the move over a drag.
            SetTimer(RestoreFloating.Bind(frames, hwnd, saved, true), -300)
            return
        }
    } catch {
        ; The target or pipe may disappear while the timer is pending.
        return
    } finally {
        if frames.Get(hwnd, 0) = saved && (notify || saved.pending)
            frames.Delete(hwnd)
    }
}

ToggleFloating() {
    static frames := Map()
    hwnd := WinExist("A")
    if !hwnd
        return
    try {
        state := FocusedState(hwnd)
        saved := frames.Get(hwnd, 0)
        if InStr(state, '"is_floating":false') {
            if Trim(LwmRequest("float"), "`r`n") = '{"status":"ok"}' && saved {
                saved.pending := true
                ; Let the 150 ms animation and 250 ms suppression period end.
                SetTimer(RestoreFloating.Bind(frames, hwnd, saved), -300)
            }
            return
        }
        if !InStr(state, '"is_floating":true')
            return
        frame := 0
        try frame := FloatingFrame(hwnd)
        ; A quick second press must not replace the original with the
        ; temporary 800x600 default or leave its timer active.
        if saved && saved.pending && frame && frame.key = saved.key
            frame := saved.Clone()
        if saved
            frames.Delete(hwnd)
        if !WinActive(hwnd) || Trim(LwmRequest("tile"), "`r`n") != '{"status":"ok"}'
            return
        if frame {
            frame.pending := false
            frames[hwnd] := frame
        }

        ; v0.4.7 tiles without scrolling. Refocus the same row to respect
        ; just_in_view. IPC omits row_index for a single row and counts from 0.
        state := FocusedState(hwnd)
        if !InStr(state, '"is_floating":false')
            return
        row := 0
        if InStr(state, '"row_index"') {
            if !RegExMatch(state, '"row_index":(\d+)', &match)
                return
            row := match[1]
        }
        if WinActive(hwnd)
            LwmRequest("focus_row", row)
    } catch {
        ; A timeout can occur after the daemon applied the change. Never retry.
        return
    }
}

; query_workspace returns only the focused monitor's active workspace. Match
; the tiled focus against the foreground HWND to exclude floats and stale focus.
ColumnAction(state, hwnd, direction) {
    if !RegExMatch(state, '"focused_column":(\d+),"focused_window":(\d+)', &focus)
        || !RegExMatch(state, '"focused_row":(\d+),"rows":\[', &row)
        return ""
    ; Splitting at each object start leaves a prefix before the zero-based items.
    rows := StrSplit(state, '{"columns":[')
    if !rows.Has(row[1] + 2)
        return ""
    columns := StrSplit(rows[row[1] + 2], '"window_ids":[')
    index := focus[1] + 2
    if !columns.Has(index) || !RegExMatch(columns[index], '^([0-9,]+)\]', &members)
        return ""
    ids := StrSplit(members[1], ",")
    if !ids.Has(focus[2] + 1) || ids[focus[2] + 1] != hwnd
        return ""
    if ids.Length > 1
        return "expel_to_" direction
    if direction = "left" ? index > 2 : index < columns.Length
        return "move_window_" direction
    return ""
}

; Queue key presses while the previous action is being applied. Re-read the
; layout after each acknowledgement, including for two rapid presses.
ConsumeOrExpel(direction := "") {
    static queue := []
    Critical
    if direction != "" {
        queue.Push({hwnd: WinExist("A"), direction: direction})
        if queue.Length = 1
            SetTimer(ConsumeOrExpel, -1)
        return
    }
    while queue.Length {
        item := queue[1]
        Critical "Off"
        try {
            if item.hwnd && WinActive(item.hwnd) {
                action := ColumnAction(LwmRequest("query_workspace"), item.hwnd, item.direction)
                if action != "" && WinActive(item.hwnd) {
                    if Trim(LwmRequest(action), "`r`n") != '{"status":"ok"}'
                        throw Error("LeopardWM rejected the column action")
                }
            }
        } catch {
            ; Never replay queued keys after a timeout or daemon restart.
            queue.Length := 0
            return
        }
        Critical
        queue.RemoveAt(1)
    }
}

; WezTerm may reuse an existing process. Never guess between two new windows.
NewWezTermWindow(selector, existing) {
    target := 0
    for hwnd in WinGetList(selector) {
        if existing.Has(hwnd)
            continue
        if target
            return -1
        target := hwnd
    }
    return target
}

LaunchWezTerm() {
    static selector := "ahk_class org.wezfurlong.wezterm ahk_exe wezterm-gui.exe"
    previous := WinExist("A")
    existing := Map()
    for hwnd in WinGetList(selector)
        existing[hwnd] := true
    Run("wezterm-gui.exe start")
    start := A_TickCount
    while A_TickCount - start < 10000 {
        Sleep(50)
        ; Read the foreground first so a terminal appearing during enumeration
        ; isn't mistaken for an unrelated application.
        current := WinExist("A")
        target := NewWezTermWindow(selector, existing)
        if target = -1 || (current && current != previous && current != target)
            return
        if target {
            ; A fast launch can beat the release of Alt+T. Watch only for a
            ; new key down for one second, passing keys through without text capture.
            guard := InputHook("V L0 I1 T1")
            guard.KeyOpt("{All}", "E")
            guard.Start()
            try SettleWezTerm(target, previous, selector, existing, guard)
            catch {
                ; The window can close between enumeration and any Win* call.
                return
            } finally guard.Stop()
            return
        }
    }
}

; Only recover focus in the first second. A late DPI resize can still put
; the previous tile above an active terminal, so check Z order for 2.5 s.
SettleWezTerm(target, previous, selector, existing, guard) {
    pid := WinGetPID(target)
    start := A_TickCount, nextTry := 150, nextOrderCheck := 250
    refreshed := false
    while A_TickCount - start < 2500 {
        Sleep(refreshed ? 150 : 50)
        if NewWezTermWindow(selector, existing) != target
            || WinGetPID(target) != pid || WinGetMinMax(target) = -1
            return
        current := WinExist("A")
        elapsed := A_TickCount - start
        if elapsed > 2500
            return
        if current = target {
            if elapsed < nextOrderCheck && elapsed < 1000
                continue
            raised := RaiseWezTerm(target, previous)
            nextOrderCheck := elapsed + 200
            if elapsed >= 1000 && (!refreshed || raised) && WinActive(target) {
                DllCall("User32\NotifyWinEvent", "UInt", 0x800B, "Ptr", target, "Int", 0, "Int", 0)
                refreshed := true
            }
            continue
        }
        if elapsed >= 1000 || (current && current != previous)
            return
        if !current || elapsed < nextTry
            continue
        ; Don't undo a click or Alt+Tab back to the original application.
        if !guard.InProgress || A_TimeIdleMouse < elapsed || !WinActive(previous)
            return
        ; At most three attempts (150, 450 and 750 ms) within the first second.
        WinActivate(target)
        nextTry := elapsed + 300
    }
}

; WinActivate can leave an already active window below the tile in Z order.
; Only raise it in the ordinary window band. Never pin a float.
RaiseWezTerm(target, previous) {
    for hwnd in WinGetList() {
        if hwnd = target
            break
        if hwnd = previous && WinActive(target) {
            WinMoveTop(target)
            return true
        }
    }
    return false
}

; Cycle visible windows of the active application in Z order.
CycleApp(reverse) {
    active := WinExist("A")
    if !active
        return
    windows := WinGetList("ahk_exe " WinGetProcessName(active))
    if windows.Length < 2
        return
    if reverse
        WinActivate(windows[windows.Length])
    else {
        WinMoveBottom(active)
        WinActivate(windows[2])
    }
}

; A blank last column means the binding is shared. Read native keys from
; the running daemon, including aliases and any defaults it restored.
ShortcutRows(hotkeys) {
    rows := [
        ["Alt+Shift+/", "快捷键面板", "选择终端背景"],
        ["Alt+F1", "快捷键面板", "快捷键面板"],
        ["Alt+V", "切换浮动与平铺", ""],
        ["Alt+[", "移入左侧列", "上一个标签页"],
        ["Alt+]", "移入右侧列", "下一个标签页"],
        ["Alt+A", "平铺时向左合入或拆出", "接受建议（Nu 插入模式）"],
        ["Alt+D", "平铺时向右合入或拆出", "向下滚动 5 行"],
        ["Alt+T", "打开 WezTerm", "新建标签页"],
        ["Alt+Q", "关闭窗口", "关闭当前标签页"],
        ["Alt+N", "切换浮动与平铺焦点", "新建终端窗口"],
        ["Alt+H", "向左聚焦", "切换到左侧窗格"],
        ["Alt+J", "向下聚焦", "切换到下方窗格"],
        ["Alt+K", "向上聚焦", "切换到上方窗格"],
        ["Alt+L", "向右聚焦", "切换到右侧窗格"],
        ["Alt+Left", "向左聚焦", "移到行首"],
        ["Alt+Right", "向右聚焦", "移到行尾"],
        ["Alt+F", "最大化当前列", "显示或隐藏标签栏"],
        ["Alt+U", "下一个工作区", "向上滚动 5 行"],
        ["Alt+Shift+U", "移到下一个工作区", "快速打开网址"],
        ["Alt+Shift+R", "循环切换窗口高度", "调整窗格大小"],
        ["Alt+,", "合入右侧窗口", "上一张终端背景"],
        ["Alt+.", "向右拆出窗口", "下一张终端背景"],
        ["Alt+B", "切换桌面壁纸（YASB）", "YASB 全局快捷键"],
        ["Alt+Win+O", "打开 OpenCode", ""],
        ["Alt+Shift+E", "退出窗口管理器", ""],
        ["Alt+~ / Alt+Shift+~", "切换同一应用的窗口（反向加 Shift）", ""],
        ["Alt+滚轮", "向左或向右聚焦", ""],
        ["Alt+Shift+滚轮", "移动列", ""],
        ["Ctrl+Alt+滚轮", "切换工作区", ""],
        ["Ctrl+Alt+Shift+滚轮", "移动到相邻工作区", ""],
        ["Alt+鼠标侧键", "向上或向下聚焦", ""],
        ["Alt+鼠标中键", "关闭窗口", ""],
        ["PrintScreen / Alt+Win+A", "区域截图", ""],
        ["Ctrl+PrintScreen / Alt+Win+Shift+A", "当前窗口截图", ""],
        ["Shift+PrintScreen / Alt+Win+Ctrl+Shift+A", "手动选择显示器截图", ""]
    ]
    ; IPC v4 emits compact objects. Match the quoted bindings individually
    ; so punctuation keys (including a literal ']') cannot end the array.
    pattern := '"label":"([^"]+)","group":"[^"]*","bindings":\[("[^"]+"(?:,"[^"]+")*)\],"enabled":true'
    pos := 1
    while RegExMatch(hotkeys, pattern, &item, pos) {
        for key in StrSplit(Trim(item[2], '"'), '","')
            rows.Push([key, item[1], ""])
        pos := item.Pos + item.Len
    }
    return rows
}

ShowShortcutGuide() {
    static opening := false
    if opening
        return
    opening := true
    try {
        hotkeys := ""
        try hotkeys := LwmRequest("query_hotkeys")
        text := "LeopardWM`t浮动 WezTerm`n"
        if !InStr(hotkeys, '"status":"hotkey_list"')
            text .= "提示`t无法读取原生按键，仅显示辅助脚本快捷键。`t`n"
        for row in ShortcutRows(hotkeys)
            text .= row[1] "`t" row[2] "`t" row[3] "`n"

        pathBuffer := Buffer(520)
        if !DllCall("GetTempFileNameW", "Str", A_Temp, "Str", "lwm", "UInt", 0, "Ptr", pathBuffer)
            throw OSError()
        path := StrGet(pathBuffer, "UTF-16")
        try {
            FileAppend(text, path, "UTF-8-RAW")
            script := EnvGet("USERPROFILE") "\Documents\Scripts\Show-WindowShortcuts.ps1"
            RunWait('pwsh.exe -NoProfile -WindowStyle Hidden -File "' script '" LeopardWM -Guide "' path '"', , "Hide")
        } finally FileDelete(path)
    } finally {
        opening := false
    }
}

ToggleShortcutGuide(*) {
    hwnd := WinExist("CapsLayer · 快捷键 · LeopardWM ahk_class AutoHotkeyGUI")
    if !hwnd
        hwnd := WinExist("LeopardWM · 快捷键 ahk_exe pwsh.exe")
    if hwnd
        WinClose(hwnd)
    else
        ; Return from the hotkey so it can close the panel while RunWait is active.
        SetTimer(ShowShortcutGuide, -1)
}

#HotIf UseManagerKeys(true)
!a::ConsumeOrExpel("left")
!d::ConsumeOrExpel("right")

#HotIf UseManagerKeys()
![::ManagerAction("move_window_left")
!]::ManagerAction("move_window_right")
!,::ManagerAction("consume_from_right")
!.::ManagerAction("expel_to_right")
!Left::ManagerAction("focus_left")
!Right::ManagerAction("focus_right")
!h::ManagerAction("focus_left")
!j::ManagerAction("focus_down")
!k::ManagerAction("focus_up")
!l::ManagerAction("focus_right")
!f::ManagerAction("maximize_column")
!n::ManagerAction("switch_focus_floating_tiling")
!q::ManagerAction("close_window")
!u::ManagerAction("workspace_next")
!+u::ManagerAction("move_to_workspace_next")
!+r::ManagerAction("cycle_height")
!t::LaunchWezTerm()
!+SC035::ToggleShortcutGuide()

#HotIf ProcessExist("leopardwm.exe")
!F1::ToggleShortcutGuide()
!v::{
    ToggleFloating()
    KeyWait("v")
}
!WheelUp::Lwm("focus left")
!WheelDown::Lwm("focus right")
!+WheelUp::Lwm("move left")
!+WheelDown::Lwm("move right")
^!WheelUp::Lwm("workspace-prev", true)
^!WheelDown::Lwm("workspace-next", true)
^!+WheelUp::Lwm("move-to-workspace-prev", true)
^!+WheelDown::Lwm("move-to-workspace-next", true)
!XButton2::Lwm("focus up")
!XButton1::Lwm("focus down")
!MButton::Lwm("close-window")
!SC029::CycleApp(false)
!+SC029::CycleApp(true)

!#o::Run("wezterm-gui.exe start -- opencode.exe")
!+e::Lwm("stop")

; Use Windows Snipping Tool for interactive capture and the clipboard for windows.
PrintScreen::
!#a::Run("ms-screenclip:")
^PrintScreen::
!#+a::Send("!{PrintScreen}")
+PrintScreen::
!#^+a::Run("ms-screenclip:") ; Select the display area interactively.
#HotIf
