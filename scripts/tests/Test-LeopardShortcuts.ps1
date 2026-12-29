# Run with pwsh -NoProfile -File scripts/tests/Test-LeopardShortcuts.ps1.
# Run the shortcut logic under AutoHotkey v2, with no daemon or desktop.
$ErrorActionPreference = 'Stop'
$config = Join-Path $PSScriptRoot '../../home/.chezmoitemplates/windows/windows-apps/leopardwm/config'
$source = Get-Content -Raw (Join-Path $config 'shortcuts.ahk')
$bindings = Get-Content -Raw (Join-Path $config 'config.toml')

# A second binding, either in the daemon or outside the right #HotIf block,
# would consume the keystroke even when the guard lets it through.
$handlers = @{}
$guard = ''
foreach ($line in $source -split '\r?\n') {
    if ($line -match '^#HotIf\b') {
        $guard = $line
    } elseif ($line -match '^(![^:\s]+)::(.+)$') {
        $handlers.Add($Matches[1], "$guard $($Matches[2])")
    }
}
function Assert-Shortcut($Key, $Handler, $Condition = 'UseManagerKeys()') {
    $chord = $Key.Replace('!+', 'Alt+Shift+').Replace('!', 'Alt+').Replace('SC035', '/')
    if ($handlers[$Key] -ne "#HotIf $Condition $Handler" -or
        $bindings -match ('(?m)^"' + [regex]::Escape($chord) + '"\s*=')) {
        throw "$chord must be handled exclusively by $Handler under $Condition"
    }
}
Assert-Shortcut '!a' 'ConsumeOrExpel("left")' 'UseManagerKeys(true)'
Assert-Shortcut '!d' 'ConsumeOrExpel("right")' 'UseManagerKeys(true)'
Assert-Shortcut '!t' 'LaunchWezTerm()'
Assert-Shortcut '!+SC035' 'ToggleShortcutGuide()'
Assert-Shortcut '!F1' 'ToggleShortcutGuide()' 'ProcessExist("leopardwm.exe")'
$actions = @{
    '![' = 'move_window_left'; '!]' = 'move_window_right'
    '!,' = 'consume_from_right'; '!.' = 'expel_to_right'
    '!h' = 'focus_left'; '!j' = 'focus_down'; '!k' = 'focus_up'; '!l' = 'focus_right'
    '!Left' = 'focus_left'; '!Right' = 'focus_right'
    '!f' = 'maximize_column'; '!q' = 'close_window'; '!n' = 'switch_focus_floating_tiling'
    '!u' = 'workspace_next'; '!+u' = 'move_to_workspace_next'; '!+r' = 'cycle_height'
}
foreach ($key in $actions.Keys) {
    Assert-Shortcut $key ('ManagerAction("' + $actions[$key] + '")')
}
foreach ($direction in 'down','up') {
    if ($bindings -notmatch ('(?m)^"Alt\+' + $direction + '"\s*=\s*"focus_' + $direction + '"')) {
        throw "Alt+$direction must stay native for overview navigation"
    }
}
$disabled = [regex]::Match($bindings, '(?ms)^disabled\s*=\s*\[[^\]]*\]').Value
foreach ($action in 'move_window_left','move_window_right','close_window','maximize_column','cycle_height','toggle_floating','focus_left','focus_right') {
    if (!$disabled.Contains('"' + $action + '"')) {
        throw "Disable $action to prevent the daemon from restoring default bindings"
    }
}
if ($bindings -match '(?m)^"Alt\+V"\s*=' -or
    $source -notmatch '(?m)^!v::\{\s+ToggleFloating\(\)\s+KeyWait\("v"\)' -or
    $bindings -notmatch '(?m)^"Alt\+Shift\+V"\s*=\s*"switch_focus_floating_tiling"') {
    throw 'Alt+V must toggle once per press and leave Alt+Shift+V with LeopardWM'
}

$functions = foreach ($name in 'ColumnAction','ConsumeOrExpel','FocusedState','FloatingFrame','RestoreFloating','ToggleFloating','LaunchWezTerm',
                              'IsWezTerm','UseManagerKeys','ManagerAction','ShortcutRows') {
    if ($source -notmatch "(?ms)^$name\([^\r\n]*\) \{.*?^\}") { throw "Missing $name" }
    $body = $matches[0]
    foreach ($call in 'WinExist','WinActive','WinActivate','WinWaitActive','WinGetList','WinGetMinMax','WinGetPID','WinGetPos','GetKeyState','Run','Sleep','DllCall','SetTimer',
                      'ProcessExist','WinGetProcessName','WinGetClass') {
        $body = $body.Replace("$call(", "Mock$call(")
    }
    $body
}
$test = @'
#Requires AutoHotkey v2.0
#NoTrayIcon
#SingleInstance Off
Fail(message) {
    FileAppend(message "`n", "*")
    ExitApp(1)
}
OnError((err, *) => Fail("Line " err.Line " " err.Message))

; Supply compact IPC v4 data in the same field order as the daemon.
State(columns, col := 0, index := 0, row := 0) {
    return '{"status":"workspace_state","focused_column":' col ',"focused_window":' index
        . ',"focused_row":' row ',"rows":[{"columns":[' columns ']}]}'
}
foreground := 10, daemon := 1, overview := 0, app := "wezterm-gui.exe", switchOnQuery := 0
MockProcessExist(name) => name = "leopardwm.exe" && daemon
windowClass := "custom"
MockWinGetClass(hwnd) => windowClass
MockWinExist(id) {
    if id = "ahk_class LeopardWMOverview ahk_exe leopardwm.exe"
        return overview
    return id = "A" ? foreground : id
}
MockWinGetProcessName(hwnd) {
    if !app || hwnd != foreground
        throw Error("Window closed")
    return app
}
MockWinActive(hwnd) => hwnd = foreground
MockSetTimer(callback, delay) {
    global timers
    timers.Push({callback: callback, delay: delay})
}
FireTimer() {
    job := timers.RemoveAt(1)
    if job.delay > -250
        Fail("Do not race the WM layout suppression interval")
    job.callback.Call()
}
LwmRequest(command, index?, timeout := 750) {
    global calls, snapshots, ack, foreground, afterTile
    global queryTimeout
    calls .= (calls = "" ? "" : ",") command (IsSet(index) ? " " index : "")
    if command = "query_focused" {
        queryTimeout := timeout
        if switchOnQuery
            foreground := switchOnQuery
        state := snapshots.RemoveAt(1)
        if state = "timeout"
            throw Error("IPC timeout")
        return state
    }
    if command = "tile" {
        foreground := afterTile
        if ack = "timeout"
            throw Error("IPC timeout")
    }
    return command = "query_workspace" ? snapshots.RemoveAt(1) : ack
}
Test(title, keys, states, expected, reply := '{"status":"ok"}') {
    global calls, snapshots, timers, ack
    calls := "", snapshots := states, timers := [], ack := reply
    ; Deliver both presses before running the timer, without a clock or sleeps.
    for direction in keys
        ConsumeOrExpel(direction)
    if timers.Length != 1
        Fail(title " expected one scheduled worker")
    timers[1].callback.Call()
    if calls != expected || snapshots.Length
        Fail(title " expected " expected ", got " calls)
    FileAppend("PASS " title "`n", "*")
}

first := State('{"window_ids":[10]},{"window_ids":[20]},{"window_ids":[30]}')
last := State('{"window_ids":[20]},{"window_ids":[30]},{"window_ids":[10]}', 2)
stack := State('{"window_ids":[20,10]},{"window_ids":[30]}', 0, 1)
lastStack := State('{"window_ids":[20]},{"window_ids":[30,10]}', 1, 1)
rows := '{"window_ids":[90]}]},{"columns":[{"window_ids":[10,20]}'
query := "query_workspace"
Test("Alt+D twice", ["right","right"], [first,stack], query ",move_window_right," query ",expel_to_right")
Test("Alt+A twice", ["left","left"], [last,lastStack], query ",move_window_left," query ",expel_to_left")
Test("Reverse direction", ["right","left"], [first,stack], query ",move_window_right," query ",expel_to_left")
Test("Split an existing stack in the focused row", ["left"], [State(rows,0,0,1)], query ",expel_to_left")
Test("No neighbor at either edge", ["left","right"], [first,last], query "," query)
Test("Floating or stale foreground", ["left"], [State('{"window_ids":[20,100]}',0,1)], query)
Test("Invalid focus index", ["right"], [State('{"window_ids":[10]}',0,1)], query)
Test("Unavailable workspace", ["right"], ['{"status":"error"}'], query)
Test("Drop queued key on rejection", ["right","right"], [first], query ",move_window_right", '{"status":"error"}')

TestToggle(title, states, expected, nextForeground := 10, reply := '{"status":"ok"}') {
    global foreground, afterTile, calls, snapshots, ack
    foreground := 10, afterTile := nextForeground, calls := "", snapshots := states, ack := reply
    ToggleFloating()
    if calls != expected || snapshots.Length
        Fail(title " expected " expected ", got " calls)
    FileAppend("PASS " title "`n", "*")
}
; Simulate a maximized window for the IPC-only tests, with no frame to save.
maximized := true
focused := '{"status":"focused_window","window_id":10,"column_index":2,"window_index":0,'
floating := focused '"is_floating":true}'
tiled := focused '"is_floating":false}'
check := "query_focused,tile,query_focused"

; An empty reply here means the keyboard guard must not touch the pipe.
TestGuard(title, tiledOnly, expected, reply := "", switchTo := 0) {
    global calls, snapshots, queryTimeout, foreground, switchOnQuery
    calls := "", snapshots := reply = "" ? [] : [reply], queryTimeout := 0
    switchOnQuery := switchTo
    actual := UseManagerKeys(tiledOnly)
    switchOnQuery := 0, foreground := 10
    if actual != expected || snapshots.Length || calls != (reply = "" ? "" : "query_focused")
        || queryTimeout != (reply = "" ? 0 : 60)
        Fail(title " guard=" actual ", calls=" calls ", timeout=" queryTimeout)
    FileAppend("PASS " title "`n", "*")
}
stale := StrReplace(tiled, "10", "100")
for tiledOnly in [false, true] {
    mode := tiledOnly ? "Alt+A/D" : "Shared shortcuts"
    daemon := 0
    TestGuard(mode " without daemon", tiledOnly, false)
    daemon := 1, overview := 30
    TestGuard(mode " in overview", tiledOnly, false)
    overview := 0, foreground := 0
    TestGuard(mode " with no foreground", tiledOnly, false)
    app := "WEZTERM-GUI.EXE"
    TestGuard(mode " in tiled WezTerm", tiledOnly, true, tiled)
    TestGuard(mode " in floating WezTerm", tiledOnly, false, floating)
    TestGuard(mode " with stale HWND", tiledOnly, false, stale)
    TestGuard(mode " with foreground change", tiledOnly, false, tiled, 20)
    TestGuard(mode " on IPC timeout", tiledOnly, false, "timeout")
    TestGuard(mode " on IPC error", tiledOnly, false, '{"status":"error"}')
}
app := ""
windowClass := "org.wezfurlong.wezterm"
TestGuard("Floating terminal with inaccessible process", false, false, floating)
windowClass := "custom"
TestGuard("Closed terminal during process lookup", false, false)
app := "Argus.exe"
TestGuard("Skip IPC for ordinary applications", false, true)
TestGuard("Alt+A/D in another tiled application", true, true, tiled)
TestGuard("Alt+A/D in another floating application", true, false, floating)
TestGuard("Alt+A/D requires matching HWND in any application", true, false, stale)

; A previous guard decision is not permission to act on a new foreground.
TestAction(title, action, states, expected, switchTo := 0) {
    global calls, snapshots, foreground, switchOnQuery, ack
    calls := "", snapshots := states, ack := '{"status":"ok"}', switchOnQuery := switchTo
    ManagerAction(action)
    switchOnQuery := 0, foreground := 10
    if calls != expected || snapshots.Length
        Fail(title " expected " expected ", got " calls)
    FileAppend("PASS " title "`n", "*")
}
TestAction("Move ordinary floating app", "move_window_left", [floating], "query_focused,move_window_left")
TestAction("Navigate from an empty workspace", "workspace_next", [], "workspace_next")
app := "wezterm-gui.exe"
TestAction("Move tiled terminal", "move_window_right", [tiled], "query_focused,move_window_right")
TestAction("Do not move floating terminal", "move_window_left", [floating], "query_focused")
TestAction("Do not switch workspace from floating terminal", "workspace_next", [floating], "query_focused")
TestAction("Do not close stale target", "close_window", [stale], "query_focused")
TestAction("Cancel close during focus change", "close_window", [tiled], "query_focused", 20)
TestAction("Cancel move on timeout", "move_to_workspace_next", ["timeout"], "query_focused")

TestGuide() {
    hotkeys := '{"status":"hotkey_list","hotkeys":['
        . '{"action_id":"focus_up","label":"Focus up","group":"Focus","bindings":["Alt+Up","Ctrl+Alt+K"],"enabled":true},'
        . '{"action_id":"close_window","label":"Close window","group":"Window","bindings":["Ctrl+Alt+W"],"enabled":false},'
        . '{"action_id":"focus_right","label":"Focus right","group":"Focus","bindings":["Ctrl+]"],"enabled":true}],'
        . '"scroll_modifier":"none","issues":[{"binding":"Ctrl+Nope","action_id":"focus_left","message":"invalid key chord"}]}'
    custom := ShortcutRows("")
    guide := ShortcutRows(hotkeys)
    if guide.Length != custom.Length + 3
        Fail("Only enabled native shortcuts belong in the guide")
    byKey := Map()
    for row in guide {
        if row.Length != 3 || !row[1] || !row[2] || byKey.Has(row[1])
            Fail("Missing or duplicate guide entry " row[1])
        byKey[row[1]] := row
    }
    for key, label in Map("Alt+Up", "Focus up", "Ctrl+Alt+K", "Focus up", "Ctrl+]", "Focus right") {
        if byKey[key][2] != label || byKey[key][3] != ""
            Fail("Wrong native shortcut " key)
    }
    if byKey.Has("Ctrl+Alt+W") || byKey.Has("Ctrl+Nope")
        Fail("Disabled shortcut or issue leaked into guide")
    for key in ["Alt+[", "Alt+]", "Alt+A", "Alt+D", "Alt+T", "Alt+Shift+/", "Alt+F1", "Alt+Left", "Alt+Right", "Alt+H", "Alt+J", "Alt+K", "Alt+L"] {
        if !byKey[key][3]
            Fail("Missing floating terminal shortcut " key)
    }
    if byKey["Alt+["][2] = byKey["Alt+]"][2] || byKey["Alt+["][3] = byKey["Alt+]"][3]
        Fail("Both bracket directions must be distinguishable in both columns")
    FileAppend("PASS Shortcut guide with native and custom bindings`n", "*")
}
TestGuide()

TestToggle("Reveal newly tiled window", [floating,tiled], check ",focus_row 0")
TestToggle("Preserve the active row", [floating,focused '"row_index":2,"is_floating":false}'], check ",focus_row 2")
TestToggle("Float without scrolling", [tiled], "query_focused,float")
TestToggle("Stale focus before toggle", [StrReplace(floating, "10", "100")], "query_focused")
TestToggle("Changed WM focus after tiling", [floating,StrReplace(tiled, "10", "100")], check)
TestToggle("Changed Windows foreground after tiling", [floating,tiled], check, 20)
TestToggle("Still floating", [floating,floating], check)
TestToggle("Invalid row", [floating,focused '"row_index":null,"is_floating":false}'], check)
TestToggle("Rejected tile", [floating], "query_focused,tile", 10, '{"status":"error"}')
TestToggle("Do not retry on timeout", [floating], "query_focused,tile", 10, "timeout")

MockWinGetMinMax(hwnd) => maximized
MockWinGetPID(hwnd) {
    if !processId
        throw Error("Window closed")
    return processId
}
MockWinGetPos(&x, &y, &w, &h, hwnd) {
    x := bounds[1], y := bounds[2], w := bounds[3], h := bounds[4]
}
MockGetKeyState(key, mode) => dragging
MockDllCall(name, args*) {
    global actions, context
    switch name {
        case "User32\SetThreadDpiAwarenessContext":
            old := context, context := args[2]
            return old
        case "User32\MonitorFromWindow":
            return monitor
        case "User32\GetDpiForWindow":
            return dpi
        case "User32\GetMonitorInfoW":
            NumPut("Int", -1920, "Int", 0, "Int", 0, "Int", workBottom, args[4], 20)
            return 1
        case "User32\SetWindowPos":
            if context != -4 || !MockWinActive(args[2]) || args[14] != 0x4214
                Fail("Unsafe placement request")
            actions .= "place " args[2] " " args[6] " " args[8] " " args[10] " " args[12] " "
            return 1
        case "User32\NotifyWinEvent":
            if args[2] != 0x800B || !MockWinActive(args[4])
                Fail("Invalid refresh request")
            actions .= "refresh " args[4]
        default:
            Fail("Unexpected API " name)
    }
}

TestRestore(title, change := "", expected := "") {
    global foreground, afterTile, calls, snapshots, ack, timers, actions, context
    global maximized, processId, monitor, dpi, workBottom, dragging, bounds
    foreground := 10, afterTile := 10, calls := "", actions := "", timers := [], context := -2
    maximized := false, processId := 42, monitor := 7, dpi := 120, workBottom := 1040, dragging := false
    bounds := [-1650, 130, 1167, 741], ack := '{"status":"ok"}'
    if change = "noCapture"
        processId := 0
    snapshots := [floating, tiled]
    ToggleFloating()
    if calls != check ",focus_row 0" || timers.Length || context != -2
        Fail(title " failed to tile and follow the window")
    if change = "noCapture" {
        processId := 42, snapshots := [tiled]
        ToggleFloating()
        if timers.Length || calls != check ",focus_row 0,query_focused,float"
            Fail("A failed capture must retain native floating placement")
        FileAppend("PASS " title "`n", "*")
        return
    }
    if change = "hwnd" {
        foreground := 11, snapshots := [StrReplace(tiled, "10", "11")]
        ToggleFloating()
        if timers.Length
            Fail("A different window inherited the saved position")
        foreground := 10
    }
    if change = "rejected" {
        snapshots := [tiled], ack := '{"status":"error"}'
        ToggleFloating()
        if timers.Length
            Fail("A rejected float scheduled a restore")
        ack := '{"status":"ok"}'
    }
    snapshots := [tiled], bounds := [-1360, 220, 800, 600]
    ToggleFloating()
    if timers.Length != 1 || actions != "" || snapshots.Length
        Fail(title " expected one deferred restore")
    if change = "rapid" {
        snapshots := [floating, tiled, tiled]
        ToggleFloating()
        ToggleFloating()
        FireTimer()
        if actions != "" || timers.Length != 1 || snapshots.Length
            Fail("Rapid toggle replayed a stale restore")
    }
    snapshots := [floating]
    switch change {
        case "closed": processId := 0
        case "pid": processId := 99
        case "monitor": monitor := 8
        case "dpi": dpi := 144
        case "work": workBottom := 960
        case "drag": dragging := true
        case "maximized": maximized := true
        case "focus": foreground := 20, snapshots := []
        case "wm": snapshots := [StrReplace(floating, "10", "11")]
        case "tiled": snapshots := [tiled]
    }
    FireTimer()
    if timers.Length {
        if change = "lost" {
            foreground := 20
        } else {
            snapshots := [floating]
        }
        FireTimer()
    }
    if actions != expected || timers.Length || snapshots.Length || context != -2
        Fail(title " expected " expected ", got " actions)
    foreground := 10, snapshots := [tiled]
    ToggleFloating()
    if timers.Length || snapshots.Length
        Fail(title " reused a consumed frame")
    FileAppend("PASS " title "`n", "*")
}
placed := "place 10 -1650 130 1167 741 "
TestRestore("Restore physical bounds on a negative-coordinate display", "", placed "refresh 10")
TestRestore("Keep frames separate by HWND", "hwnd", placed "refresh 10")
TestRestore("Retain the frame when float is rejected", "rejected", placed "refresh 10")
TestRestore("Rapid toggles preserve the original position", "rapid", placed "refresh 10")
TestRestore("Cancel refresh after focus loss", "lost", placed)
TestRestore("Fall back to native placement if capture fails", "noCapture")
for reason in ["closed", "pid", "monitor", "dpi", "work", "drag", "maximized", "focus", "wm", "tiled"]
    TestRestore("Cancel unsafe restore on change to " reason, reason)

; HWND 10 is the original app, 20 an existing terminal and 30 a new terminal.
MockRun(command) {
    if command != "wezterm-gui.exe start"
        Fail("Unexpected launch command")
}
MockWinGetList(selector) => windows.RemoveAt(1)
MockWinActivate(hwnd) {
    global foreground, actions
    foreground := hwnd
    actions .= "activate " hwnd " "
}
MockWinWaitActive(hwnd, *) => MockWinActive(hwnd)
MockSleep(ms) {
    global foreground
    foreground := focusChanges.RemoveAt(1)
}
TestLaunch(title, lists, focus, expected) {
    global foreground, windows, focusChanges, actions
    foreground := 10, windows := lists, focusChanges := focus, actions := ""
    LaunchWezTerm()
    if actions != expected || windows.Length || focusChanges.Length
        Fail(title " expected " expected ", got " actions)
    FileAppend("PASS " title "`n", "*")
}
TestLaunch("Raise new terminal only", [[20],[20,30]], [10,10,30], "activate 30 refresh 30")
TestLaunch("Already focused", [[20],[30,20]], [30,30,30], "refresh 30")
TestLaunch("Transient empty foreground", [[20],[20],[30,20]], [0,10,10,30], "activate 30 refresh 30")
TestLaunch("User switched before launch", [[20],[20]], [40], "")
TestLaunch("User switched during placement", [[20],[20,30]], [30,40], "")
TestLaunch("User switched before refresh", [[20],[20,30]], [30,30,40], "")
TestLaunch("Two new terminals", [[20],[20,30,40]], [10], "")
ExitApp(0)
'@

$ahk = Join-Path $env:ProgramFiles 'AutoHotkey\v2\AutoHotkey64.exe'
($test + "`n" + ($functions -join "`n")) | & $ahk /ErrorStdOut * | Write-Output
if ($LASTEXITCODE) { throw "Shortcut tests exited with $LASTEXITCODE" }
